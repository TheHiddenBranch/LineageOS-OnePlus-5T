# Unofficial LineageOS 24.0 for OnePlus 5T (`dumpling`)

## Disclaimer

This is an unofficial build for the OnePlus 5T (`dumpling`). It may contain bugs and can cause data loss or device damage. Use it at your own risk; no warranty or liability for damage is assumed. The build and this documentation were created with AI assistance.

However, the developer runs the ROM reliably on his personal phone in everyday use. ;)

## Project goals

- Make LineageOS 24.0 bootable on the OnePlus 5T (done).
- Replace the downstream vendor kernel with a current mainline Linux kernel (working).

The long-term goal is to meet the requirements for official LineageOS support. All OnePlus 5T owners are welcome to test the build and report bugs to help improve its stability and hardware support.

For general discussion or help, please use the [XDA Forum](https://xdaforums.com/t/rom-unofficial-17-lineageos-24-for-oneplus-5t-dumpling.4809861/) thread.

## Install the existing build

The installation itself can be performed from any previous system. The bootloader must already be unlocked. Back up important data before proceeding.

> [!IMPORTANT]
> Before installing, make sure you have updated to the latest STOCK ROM so that the modem drivers are up to date.

### Download the release files

[Download](https://github.com/TheHiddenBranch/LineageOS-OnePlus-5T/releases/latest) all three files from the same release:

- `recovery.img`
- `lineage-24.0-[RELEASE]-UNOFFICIAL-dumpling.zip`
- `lineage-24.0-[RELEASE]-UNOFFICIAL-dumpling.zip.sha256sum`

After downloading, open a terminal in the folder containing the three release files and verify the ZIP checksum:

```bash
sha256sum -c lineage-24.0-[RELEASE]-UNOFFICIAL-dumpling.zip.sha256sum
```

### Flash recovery

Install Android Platform Tools (`adb` and `fastboot`) on the computer. Power off the phone, then hold **Volume Up + Power** to enter bootloader/fastboot mode. Connect the USB cable and confirm that the computer detects the phone:

```bash
fastboot devices
```

Flash the matching recovery image:

```bash
fastboot flash recovery recovery.img
```

Use the phone's volume buttons to select **Recovery** in the bootloader menu and press Power to confirm.

### Install the ROM

> [!NOTE]
> For a **clean install from another ROM**, use **Factory reset → Format data / factory reset** in recovery before sideloading. This erases apps, settings, and files in internal storage.

> [!NOTE]
> For an **update** from this same unofficial LineageOS 24.0 build, do not format data; sideload the newer ZIP from recovery and
reboot.

In recovery, choose **Apply update → Apply from ADB**. Then, from the download
folder on the computer, sideload the ROM:

```bash
adb sideload lineage-24.0-[RELEASE]-UNOFFICIAL-dumpling.zip
```

> [!TIP]
> Optionally, before the first reboot, sideload a [MindTheGapps](https://mindthegapps.com/) package for Android
17 and ARM64.

> [!TIP]
> For root access, sideload a [Magisk](https://github.com/topjohnwu/magisk/releases) package.

After installing the ROM and any optional packages, choose **Reboot system**.

## Build it yourself

> [!NOTE]
> This is for advanced users.

Run commands from the project root unless a step says to change directories. The source lock records the exact revisions used for a reproducible checkout; the local patches are kept under `patches/` and applied after syncing.

### Host tools and initial source download

Install the required tools (ccache, git, git-lfs, android-platform-tools) and prepare the workspace:

```bash
git clone https://github.com/TheHiddenBranch/LineageOS-OnePlus-5T.git
mkdir -p logs src tmp
source tools/envsetup.sh
```

Initialize and sync the pinned manifest:

```bash
cd src
repo init -u https://github.com/LineageOS/android.git -b lineage-24.0 \
  --git-lfs --no-clone-bundle --depth=1
cp ../manifests/sources.lock.xml .repo/manifests/sources.lock.xml
if test -f .repo/local_manifests/dumpling.xml; then
  mv .repo/local_manifests/dumpling.xml "../tmp/dumpling-local-$(date -u +%Y%m%dT%H%M%SZ).xml"
fi
repo init -m sources.lock.xml --git-lfs --no-clone-bundle --depth=1

repo sync --fail-fast --no-clone-bundle
repo manifest -r -o "../logs/manifest-$(date -u +%Y%m%dT%H%M%SZ).xml"
cd ..
```

Connect a OnePlus 5T running a compatible, rootable LineageOS build with USB debugging enabled. The extractor is included in the synced Dumpling device tree; see the [LineageOS Dumpling guide](https://wiki.lineageos.org/devices/dumpling/build/#extract-proprietary-blobs). The archive is a local backup, so you only need to extract the files from the phone once; future checkouts can restore them from the archive.

```bash
adb root
cd src/device/oneplus/dumpling
./extract-files.py
cd ../../../..
mkdir -p external/vendor
tar -czf external/vendor/vendor-oneplus.tar.gz -C src \
  vendor/oneplus/dumpling vendor/oneplus/msm8998-common
tar --no-same-owner -xzf external/vendor/vendor-oneplus.tar.gz -C src
```

### Update the sources and rebuild the ROM

Run commands from the project root. The build helper updates only the Android source checkout under `src/`; it does not update this workspace repository or download new patches. To receive changes pushed to the workspace's GitHub repository, first preserve or commit local workspace changes, then fast-forward the workspace checkout and update the Android sources:

```bash
git pull --ff-only
./tools/build.sh update
./tools/build.sh build [BUILD_JOBS] [-d]
```

On an initial setup, complete the source sync and vendor-file extraction above before running the helper. You can omit `git pull --ff-only` when the workspace repository is already current.

`update` reverses the patches when already applied, refreshes and syncs the LineageOS 24.0 sources, records and selects the new source lock, then reapplies the patches. It also applies the patches on an initial unpatched checkout. The previous source lock, revision diff, and logs are kept in `logs/`. The update stops if it finds unrelated local source changes.

`build` configures `dumpling-userdebug` and builds the ROM and recovery image. You can optionally pass a positive `BUILD_JOBS` value, as in the third command; without it, the helper uses the detected number of processors. The artifacts are written to `src/out/target/product/dumpling/`. Both actions write a timestamped log and exit status under `logs/`. The build reuses ccache when available.

Pass `-d` to have the helper temporarily apply the recovery-readable startup logging patch for that build. The flag may appear before or after `BUILD_JOBS`; without it, `DUMPLING_BOOT_LOGGING` is set to `false` and the logger is omitted.
