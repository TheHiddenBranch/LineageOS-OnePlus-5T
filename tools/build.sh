#!/usr/bin/env bash
set -Eeuo pipefail

WORKSPACE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
PATCH_DIR="$WORKSPACE/patches"
SOURCE_DIR="$WORKSPACE/src"
LOG_DIR="$WORKSPACE/logs"
TMP_DIR="$WORKSPACE/tmp"
DEBUG_PATCH="$PATCH_DIR/device/oneplus/dumpling/0004-add-recovery-readable-boot-logging.patch"
DEBUG_REPO="$SOURCE_DIR/device/oneplus/dumpling"

usage() {
    printf 'Usage: %s update | build [BUILD_JOBS] [-d]\n' "${0##*/}" >&2
    printf '  -d includes recovery-readable startup logging in this build.\n' >&2
}

fail() {
    printf 'Error: %s\n' "$*" >&2
    exit 1
}

[[ $# -ge 1 && $# -le 3 ]] || { usage; exit 2; }
ACTION="$1"
BUILD_DEBUG=false
case "$ACTION" in
    update)
        [[ $# -eq 1 ]] || { usage; exit 2; }
        ;;
    build)
        BUILD_JOBS_OVERRIDE=""
        for argument in "${@:2}"; do
            if [[ "$argument" == -d ]]; then
                [[ "$BUILD_DEBUG" == false ]] || fail "-d may only be specified once."
                BUILD_DEBUG=true
            else
                [[ "$argument" =~ ^[1-9][0-9]*$ ]] || fail "Expected a positive BUILD_JOBS value or -d."
                [[ -z "$BUILD_JOBS_OVERRIDE" ]] || fail "BUILD_JOBS may only be specified once."
                BUILD_JOBS_OVERRIDE="$argument"
            fi
        done
        ;;
    *) usage; exit 2 ;;
esac

[[ -d "$SOURCE_DIR/.repo" ]] || fail "Android source checkout not found at src/"
[[ -f "$WORKSPACE/manifests/sources.lock.xml" ]] || fail "Missing manifests/sources.lock.xml"
[[ -f "$WORKSPACE/manifests/dumpling.xml" ]] || fail "Missing manifests/dumpling.xml"
[[ -x "$WORKSPACE/tools/bin/repo" ]] || fail "Missing executable tools/bin/repo"

source "$WORKSPACE/tools/envsetup.sh"
mkdir -p "$LOG_DIR" "$TMP_DIR"

timestamp="$(date -u +%Y%m%dT%H%M%SZ)"
log_file="$LOG_DIR/$ACTION-$timestamp.log"
status_file="$LOG_DIR/$ACTION-$timestamp.status"
patches_reversed=0
debug_patch_applied_by_build=0

finish() {
    result=$?
    if [[ $debug_patch_applied_by_build -eq 1 ]]; then
        set +e
        reverse_debug_patch >> "$log_file" 2>&1
        debug_patch_cleanup_result=$?
        set -e
        if [[ $debug_patch_cleanup_result -ne 0 ]]; then
            printf 'Could not reverse the temporary startup logging patch.\n' >> "$log_file"
            [[ $result -ne 0 ]] || result=$debug_patch_cleanup_result
        fi
    fi
    if [[ $result -ne 0 && $patches_reversed -eq 1 ]]; then
        printf 'Update did not finish. Attempting to restore the workspace patches.\n' >> "$log_file"
        set +e
        restore_patches >> "$log_file" 2>&1
        recovery_result=$?
        set -e
        printf 'patch_recovery_exit_status=%s\n' "$recovery_result" >> "$log_file"
        if [[ $recovery_result -eq 0 ]]; then
            patches_reversed=0
        fi
    fi
    printf 'exit_status=%s\n' "$result" >> "$log_file"
    printf '%s\n' "$result" > "$status_file"
    if [[ $result -eq 0 ]]; then
        printf '%s completed. Log: %s\n' "$ACTION" "${log_file#"$WORKSPACE/"}"
    else
        printf '%s failed with status %s. Log: %s\n' "$ACTION" "$result" "${log_file#"$WORKSPACE/"}" >&2
    fi
}
trap finish EXIT

exec > >(tee "$log_file") 2>&1

patches=()
mapfile -t patches < <(find "$PATCH_DIR" -type f -name '*.patch' ! -path "$DEBUG_PATCH" -print | sort)
[[ ${#patches[@]} -gt 0 ]] || fail "No patches found under patches/"

repo_for_patch() {
    local relative="${1#"$PATCH_DIR/"}"
    relative="${relative%/*}"
    printf '%s/%s\n' "$SOURCE_DIR" "$relative"
}

check_patch_targets() {
    local patch repo
    for patch in "${patches[@]}"; do
        repo="$(repo_for_patch "$patch")"
        [[ -d "$repo" ]] || fail "Patch target directory is missing: ${repo#"$WORKSPACE/"}"
    done
}

reverse_patches() {
    local patch repo
    printf 'Checking all patches are applied before reversing them.\n'
    for (( index=${#patches[@]} - 1; index >= 0; index-- )); do
        patch="${patches[index]}"
        repo="$(repo_for_patch "$patch")"
        git -C "$repo" apply --check --reverse - < "$patch" || fail "Cannot safely reverse ${patch#"$WORKSPACE/"}"
    done

    printf 'Reversing patches in reverse filename order.\n'
    patches_reversed=1
    for (( index=${#patches[@]} - 1; index >= 0; index-- )); do
        patch="${patches[index]}"
        repo="$(repo_for_patch "$patch")"
        git -C "$repo" apply --reverse - < "$patch"
    done
}

patch_state() {
    local patch repo state current
    state=""
    for patch in "${patches[@]}"; do
        repo="$(repo_for_patch "$patch")"
        if git -C "$repo" apply --check --reverse - < "$patch" 2>/dev/null; then
            current="applied"
        elif git -C "$repo" apply --check - < "$patch"; then
            current="unapplied"
        else
            fail "Patch is neither cleanly applied nor cleanly unapplied: ${patch#"$WORKSPACE/"}"
        fi
        if [[ -n "$state" && "$state" != "$current" ]]; then
            fail "Patch set is partially applied. Restore one consistent patch state before updating."
        fi
        state="$current"
    done
    printf '%s\n' "$state"
}

restore_patches() {
    local patch repo
    for patch in "${patches[@]}"; do
        repo="$(repo_for_patch "$patch")"
        if git -C "$repo" apply --check --reverse - < "$patch" 2>/dev/null; then
            continue
        fi
        git -C "$repo" apply --check - < "$patch" || return 1
        git -C "$repo" apply - < "$patch" || return 1
    done
    patches_reversed=0
}

debug_patch_state() {
    if git -C "$DEBUG_REPO" apply --check --reverse - < "$DEBUG_PATCH" 2>/dev/null; then
        DEBUG_PATCH_STATE="applied"
    elif git -C "$DEBUG_REPO" apply --check - < "$DEBUG_PATCH" 2>/dev/null; then
        DEBUG_PATCH_STATE="unapplied"
    else
        fail "Startup logging patch is neither cleanly applied nor cleanly unapplied."
    fi
}

reverse_debug_patch() {
    git -C "$DEBUG_REPO" apply --check --reverse - < "$DEBUG_PATCH" || return 1
    git -C "$DEBUG_REPO" apply --reverse - < "$DEBUG_PATCH" || return 1
    debug_patch_applied_by_build=0
}

apply_patches() {
    local patch repo
    printf 'Checking all patches can be applied.\n'
    for patch in "${patches[@]}"; do
        repo="$(repo_for_patch "$patch")"
        git -C "$repo" apply --check - < "$patch" || fail "Cannot apply ${patch#"$WORKSPACE/"}"
    done

    printf 'Applying patches in filename order.\n'
    restore_patches
}

update_sources() {
    local lock_backup updated_manifest local_manifest_backup local_manifest current_patch_state
    check_patch_targets
    if [[ -f "$DEBUG_PATCH" ]]; then
        debug_patch_state
        if [[ "$DEBUG_PATCH_STATE" == "applied" ]]; then
            printf 'Removing the optional startup logging patch before source update.\n'
            reverse_debug_patch
        fi
    fi
    current_patch_state="$(patch_state)"
    if [[ "$current_patch_state" == "applied" ]]; then
        reverse_patches
    else
        printf 'Workspace patches are not yet applied. Continuing with the initial source update.\n'
    fi

    printf 'Checking source repositories for unrelated local changes.\n'
    cd "$SOURCE_DIR"
    if ! repo forall -c 'git diff --quiet && git diff --cached --quiet && test -z "$(git ls-files --others --exclude-standard)"'; then
        cd "$WORKSPACE"
        fail "Commit or otherwise resolve local source changes before updating."
    fi
    cd "$WORKSPACE"

    lock_backup="$LOG_DIR/sources.lock-before-$timestamp.xml"
    updated_manifest="$TMP_DIR/sources.lock.updated-$timestamp.xml"
    local_manifest="$SOURCE_DIR/.repo/local_manifests/dumpling.xml"
    local_manifest_backup="$TMP_DIR/dumpling-local-$timestamp.xml"
    cp "$WORKSPACE/manifests/sources.lock.xml" "$lock_backup"
    cd "$SOURCE_DIR"
    repo init -u https://github.com/LineageOS/android.git -b lineage-24.0 \
        -m default.xml --git-lfs --no-clone-bundle --depth=1
    mkdir -p .repo/local_manifests
    cp "$WORKSPACE/manifests/dumpling.xml" "$local_manifest"
    project_list="$(repo list device/oneplus/dumpling kernel/oneplus/msm8998)"
    printf '%s\n' "$project_list"
    grep -Eq '(^|[[:space:]])device/oneplus/dumpling([[:space:]]|$)' <<< "$project_list" ||
        fail "Rolling manifest does not contain device/oneplus/dumpling."
    grep -Eq '(^|[[:space:]])kernel/oneplus/msm8998([[:space:]]|$)' <<< "$project_list" ||
        fail "Rolling manifest does not contain kernel/oneplus/msm8998."
    repo sync --fail-fast --no-clone-bundle
    repo manifest -r -o "$updated_manifest"
    cd "$WORKSPACE"

    printf 'Revision changes from the previous lock:\n'
    diff -u "$lock_backup" "$updated_manifest" || [[ $? -eq 1 ]]
    cp "$updated_manifest" "$WORKSPACE/manifests/sources.lock.xml"

    cp "$WORKSPACE/manifests/sources.lock.xml" "$SOURCE_DIR/.repo/manifests/sources.lock.xml"
    if [[ -f "$local_manifest" ]]; then
        mv "$local_manifest" "$local_manifest_backup"
    fi
    cd "$SOURCE_DIR"
    repo init -m sources.lock.xml --git-lfs --no-clone-bundle --depth=1
    cd "$WORKSPACE"

    apply_patches
    printf 'Updated source lock backup: %s\n' "${lock_backup#"$WORKSPACE/"}"
    printf 'Updated source lock: manifests/sources.lock.xml\n'
    printf 'Local manifest backup: %s\n' "${local_manifest_backup#"$WORKSPACE/"}"
}

build_rom() {
    local patch
    for patch in "${patches[@]}"; do
        repo="$(repo_for_patch "$patch")"
        git -C "$repo" apply --check --reverse - < "$patch" || fail "Build requires applied patch ${patch#"$WORKSPACE/"}"
    done

    if [[ "$BUILD_DEBUG" == true ]]; then
        [[ -f "$DEBUG_PATCH" ]] || fail "Missing startup logging patch ${DEBUG_PATCH#"$WORKSPACE/"}"
        debug_patch_state
        if [[ "$DEBUG_PATCH_STATE" == "unapplied" ]]; then
            git -C "$DEBUG_REPO" apply --check - < "$DEBUG_PATCH" ||
                fail "Cannot apply ${DEBUG_PATCH#"$WORKSPACE/"}"
            git -C "$DEBUG_REPO" apply - < "$DEBUG_PATCH"
            debug_patch_applied_by_build=1
        else
            printf 'Startup logging patch is already applied.\n'
        fi
    fi

    cd "$SOURCE_DIR"
    export DUMPLING_BOOT_LOGGING="$BUILD_DEBUG"
    printf 'DUMPLING_BOOT_LOGGING=%s\n' "$DUMPLING_BOOT_LOGGING"
    source build/envsetup.sh
    if [[ -n "${BUILD_JOBS_OVERRIDE:-}" ]]; then
        export BUILD_JOBS="$BUILD_JOBS_OVERRIDE"
    fi
    breakfast dumpling userdebug
    m -j"$BUILD_JOBS" bacon recoveryimage
}

check_patch_targets
case "$ACTION" in
    update)
        update_sources
        ;;
    build)
        build_rom
        ;;
esac
