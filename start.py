"""Kioku Local Diary - Development & Build Runner

Orchestrates:
1. Environment auto-configuration (Flutter, Android SDK, ADB, Emulator)
2. Android emulator boot & dead device cleanup
3. Drift database code generation & dependency sync
4. Interactive Flutter execution (hot reload) or APK build/install
"""

import argparse
import hashlib
import os
import re
import shutil
import subprocess
import sys
import time

# Ensure stdout/stderr handles Unicode without crashing on legacy Windows consoles
if hasattr(sys.stdout, "reconfigure"):
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass


def safe_print(msg=""):
    """Print message safely across Windows/POSIX with codepage fallback."""
    try:
        print(msg, flush=True)
    except Exception:
        try:
            encoding = getattr(sys.stdout, "encoding", None) or "ascii"
            clean_msg = str(msg).encode(encoding, errors="replace").decode(encoding)
            print(clean_msg, flush=True)
        except Exception:
            pass


ROOT = os.path.dirname(os.path.abspath(__file__))
FLUTTER_DIR = os.path.join(ROOT, "flutter_mobile")
ANDROID_SDK = (
    os.environ.get("ANDROID_HOME")
    or os.environ.get("ANDROID_SDK_ROOT")
    or os.path.join(os.environ.get("LOCALAPPDATA", ""), "Android", "Sdk")
)
ADB = shutil.which("adb") or os.path.join(ANDROID_SDK, "platform-tools", "adb.exe" if os.name == "nt" else "adb")
EMULATOR = shutil.which("emulator") or os.path.join(ANDROID_SDK, "emulator", "emulator.exe" if os.name == "nt" else "emulator")
DEFAULT_AVD_NAME = "Pixel_7_API_34"
FLUTTER_APP_PACKAGE = "com.kioku.app"
FLUTTER_APP_ACTIVITY = "com.kioku.app.MainActivity"
FLUTTER = "flutter"


def find_flutter():
    """Dynamically locate flutter executable on Windows/POSIX systems."""
    for name in ["flutter.bat", "flutter"]:
        f = shutil.which(name)
        if f and os.path.exists(f):
            return f

    parent = os.path.dirname(ROOT)
    candidates = [
        os.path.join(parent, "Scrollit", "flutter", "bin", "flutter.bat" if os.name == "nt" else "flutter"),
        os.path.join(parent, "flutter", "bin", "flutter.bat" if os.name == "nt" else "flutter"),
        os.path.join(ROOT, "flutter", "bin", "flutter.bat" if os.name == "nt" else "flutter"),
        r"C:\flutter\bin\flutter.bat",
        r"C:\src\flutter\bin\flutter.bat",
        os.path.join(os.environ.get("LOCALAPPDATA", ""), "Flutter", "bin", "flutter.bat"),
        os.path.join(os.environ.get("USERPROFILE", ""), "flutter", "bin", "flutter.bat"),
        os.path.join(os.environ.get("ProgramFiles", ""), "flutter", "bin", "flutter.bat"),
    ]
    for c in candidates:
        if c and os.path.exists(c):
            return c

    for entry in os.environ.get("PATH", "").split(os.pathsep):
        if "flutter" in entry.lower():
            target = os.path.join(entry, "flutter.bat" if os.name == "nt" else "flutter")
            if os.path.exists(target):
                return target
            for marker in [r"\Desktop", r"/Desktop"]:
                if marker in entry:
                    alt_target = os.path.join(entry.replace(marker, ""), "flutter.bat" if os.name == "nt" else "flutter")
                    if os.path.exists(alt_target):
                        return alt_target
    return None


def configure_environment():
    """Ensure Flutter SDK, Android SDK, ADB, and emulator tools are in PATH and env."""
    global ANDROID_SDK, ADB, EMULATOR, FLUTTER

    paths_to_add = []

    if os.path.exists(ANDROID_SDK):
        if not os.environ.get("ANDROID_HOME"):
            os.environ["ANDROID_HOME"] = ANDROID_SDK
        if not os.environ.get("ANDROID_SDK_ROOT"):
            os.environ["ANDROID_SDK_ROOT"] = ANDROID_SDK

        platform_tools = os.path.join(ANDROID_SDK, "platform-tools")
        emulator_dir = os.path.join(ANDROID_SDK, "emulator")
        if os.path.exists(platform_tools) and platform_tools not in os.environ.get("PATH", ""):
            paths_to_add.append(platform_tools)
        if os.path.exists(emulator_dir) and emulator_dir not in os.environ.get("PATH", ""):
            paths_to_add.append(emulator_dir)

    flutter_bin = find_flutter()
    if flutter_bin:
        FLUTTER = flutter_bin
        flutter_dir = os.path.dirname(flutter_bin)
        if flutter_dir not in os.environ.get("PATH", ""):
            paths_to_add.append(flutter_dir)

    if paths_to_add:
        current_path = os.environ.get("PATH", "")
        os.environ["PATH"] = os.pathsep.join(paths_to_add + [current_path])

    ADB = shutil.which("adb") or os.path.join(ANDROID_SDK, "platform-tools", "adb.exe" if os.name == "nt" else "adb")
    EMULATOR = shutil.which("emulator") or os.path.join(ANDROID_SDK, "emulator", "emulator.exe" if os.name == "nt" else "emulator")

    # Set Gradle/JVM memory parameters so build tasks don't crash on Metaspace/Heap
    if "GRADLE_OPTS" not in os.environ:
        os.environ["GRADLE_OPTS"] = "-Dorg.gradle.jvmargs=\"-Xmx4G -XX:MaxMetaspaceSize=1536m -XX:ReservedCodeCacheSize=512m\""


def run_command(cmd, timeout=30, cwd=None, check=False):
    """Execute a subprocess safely returning (ok, stdout, stderr)."""
    try:
        shell = isinstance(cmd, str) or (os.name == "nt" and cmd[0].lower().endswith((".bat", ".cmd")))
        r = subprocess.run(
            cmd,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=timeout,
            cwd=cwd,
            shell=shell,
        )
        ok = r.returncode == 0
        stdout = (r.stdout or "").strip()
        stderr = (r.stderr or "").strip()
        if check and not ok:
            safe_print(f"  Command failed ({r.returncode}): {stderr or stdout}")
        return ok, stdout, stderr
    except subprocess.TimeoutExpired:
        if check:
            safe_print(f"  Command timed out after {timeout}s: {cmd}")
        return False, "", "Timed out"
    except Exception as ex:
        if check:
            safe_print(f"  Command exception: {ex}")
        return False, "", str(ex)


def run_streaming(cmd, timeout=900, cwd=None):
    """Execute command streaming real-time stdout/stderr so build progress is visible."""
    shell = isinstance(cmd, str) or (os.name == "nt" and cmd[0].lower().endswith((".bat", ".cmd")))
    try:
        proc = subprocess.Popen(
            cmd,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            encoding="utf-8",
            errors="replace",
            cwd=cwd,
            shell=shell,
        )
        lines = []
        start_time = time.time()
        while True:
            line = proc.stdout.readline()
            if not line and proc.poll() is not None:
                break
            if line:
                stripped = line.rstrip()
                if stripped:
                    safe_print(f"    {stripped}")
                lines.append(line)
            if timeout and (time.time() - start_time) > timeout:
                proc.kill()
                safe_print(f"  Build timed out after {timeout}s.")
                return False, "".join(lines)

        rc = proc.wait()
        return rc == 0, "".join(lines)
    except Exception as ex:
        safe_print(f"  Streaming process failed: {ex}")
        return False, ""


def is_device_alive(serial):
    """Test actual adb shell responsiveness. Rejects zombie/closed devices."""
    if not ADB or not os.path.exists(ADB):
        return False
    ok, out, _ = run_command([ADB, "-s", serial, "shell", "echo", "1"], timeout=3, check=False)
    return ok and out.strip() == "1"


def get_connected_devices():
    """Returns list of responsive, online Android devices/emulators."""
    if not ADB or not os.path.exists(ADB):
        return []
    ok, out, _ = run_command([ADB, "devices"], timeout=5, check=False)
    if not ok:
        return []

    devices = []
    for line in out.splitlines():
        line = line.strip()
        if not line or line.startswith("List of devices"):
            continue
        parts = line.split()
        if len(parts) >= 2:
            serial = parts[0]
            status = parts[1]
            if status == "device":
                if is_device_alive(serial):
                    devices.append(serial)
                else:
                    # Clean up disconnected TCP emulators (like dead BlueStacks handles)
                    if "emulator" in serial or "127.0.0.1" in serial:
                        run_command([ADB, "disconnect", serial], timeout=2, check=False)
    return devices


def is_emulator_booting():
    """Detect if an emulator is currently spinning up in offline/booting state."""
    if not ADB or not os.path.exists(ADB):
        return False
    ok, out, _ = run_command([ADB, "devices"], timeout=5, check=False)
    if ok:
        for line in out.splitlines():
            parts = line.strip().split()
            if len(parts) >= 2 and parts[1] in ("offline", "bootloader", "unauthorized") and "emulator" in parts[0]:
                return True
    return False


def list_avds():
    """List configured Android Virtual Devices."""
    if not EMULATOR or not os.path.exists(EMULATOR):
        return []
    ok, out, _ = run_command([EMULATOR, "-list-avds"], timeout=8, check=False)
    if not ok:
        return []
    return [line.strip() for line in out.splitlines() if line.strip()]


def wait_for_device(serial=None, timeout=120):
    """Wait until device boot completes (sys.boot_completed=1)."""
    safe_print(f"  Waiting for emulator to boot (up to {timeout}s)...")
    start = time.time()
    last_reported = 0

    while time.time() - start < timeout:
        target_serial = serial
        if not target_serial:
            devs = get_connected_devices()
            if devs:
                target_serial = devs[0]

        if target_serial:
            ok, out, _ = run_command([ADB, "-s", target_serial, "shell", "getprop", "sys.boot_completed"], timeout=4, check=False)
            if ok and out.strip() == "1":
                elapsed = int(time.time() - start)
                safe_print(f"  Device {target_serial} is ready (booted in {elapsed}s).")
                return target_serial

        elapsed = int(time.time() - start)
        if elapsed > 0 and elapsed % 15 == 0 and elapsed != last_reported:
            safe_print(f"  ... still booting ({elapsed}s/{timeout}s)")
            last_reported = elapsed
        time.sleep(2.5)

    safe_print("  Notice: Boot check reached timeout or device still initializing.")
    devs = get_connected_devices()
    return devs[0] if devs else None


def ensure_libsodium():
    """Ensure libsodium.dll is available in flutter_mobile for Windows local desktop/testing."""
    if os.name != "nt":
        return
    dest = os.path.join(FLUTTER_DIR, "libsodium.dll")
    if os.path.exists(dest):
        return

    pub_cache = os.path.join(os.environ.get("LOCALAPPDATA", ""), "Pub", "Cache", "hosted", "pub.dev")
    if os.path.exists(pub_cache):
        for root, _, files in os.walk(pub_cache):
            if "libsodium.dll" in files and "Release" in root:
                src = os.path.join(root, "libsodium.dll")
                try:
                    shutil.copy2(src, dest)
                    safe_print("  Synchronized libsodium.dll for Windows desktop/testing environment.")
                    break
                except Exception:
                    pass


def ensure_code_generation(force=False):
    """Ensure Drift database code generation (database.g.dart) is up to date."""
    db_g = os.path.join(FLUTTER_DIR, "lib", "core", "database", "database.g.dart")
    if force or not os.path.exists(db_g):
        safe_print("  Running Drift build_runner code generation...")
        cmd = f'"{FLUTTER}" pub run build_runner build --delete-conflicting-outputs' if os.name == "nt" else f"{FLUTTER} pub run build_runner build --delete-conflicting-outputs"
        ok, _ = run_streaming(cmd, timeout=300, cwd=FLUTTER_DIR)
        return ok
    return True


def remove_previous_apks():
    """Remove previous APKs from workspace root, releases directory, and build outputs."""
    removed = []
    target_locations = [
        ROOT,
        os.path.join(ROOT, "releases"),
        os.path.join(FLUTTER_DIR, "build"),
    ]
    for loc in target_locations:
        if not os.path.exists(loc):
            continue
        for root_dir, dirs, files in os.walk(loc):
            dirs[:] = [d for d in dirs if d not in (".git", "node_modules", ".dart_tool")]
            for f in files:
                if f.lower().endswith(".apk"):
                    full_path = os.path.join(root_dir, f)
                    try:
                        os.remove(full_path)
                        rel_path = os.path.relpath(full_path, ROOT)
                        removed.append(rel_path)
                    except Exception as ex:
                        safe_print(f"  Warning: could not delete {full_path}: {ex}")
    if removed:
        safe_print(f"  Removed {len(removed)} previous APK(s): {', '.join(removed)}")
    else:
        safe_print("  No previous APKs found.")
    return removed


def compute_sha256(filepath):
    """Compute uppercase SHA-256 hash of a file."""
    hasher = hashlib.sha256()
    with open(filepath, "rb") as f:
        while True:
            chunk = f.read(65536)
            if not chunk:
                break
            hasher.update(chunk)
    return hasher.hexdigest().upper()


def store_and_sync_apk(built_apk_path, build_mode):
    """Store the newly built APK in the main folder and synchronize releases directory."""
    if not os.path.exists(built_apk_path):
        safe_print(f"ERROR: Built APK not found at {built_apk_path}")
        return None

    apk_filename = f"app-{build_mode}.apk"
    main_folder_apk = os.path.join(ROOT, apk_filename)
    shutil.copy2(built_apk_path, main_folder_apk)
    size_mb = os.path.getsize(main_folder_apk) / (1024 * 1024)
    sha256_hash = compute_sha256(main_folder_apk)

    safe_print("\n========================================================")
    safe_print(f"  APK Stored in Main Folder: {main_folder_apk}")
    safe_print(f"  Size:    {size_mb:.1f} MB ({os.path.getsize(main_folder_apk):,} bytes)")
    safe_print(f"  SHA-256: {sha256_hash}")
    safe_print("========================================================")

    # For release builds, also synchronize releases/v1-releaseBeta.apk and releases/README.md
    if build_mode == "release":
        releases_dir = os.path.join(ROOT, "releases")
        os.makedirs(releases_dir, exist_ok=True)
        release_target = os.path.join(releases_dir, "v1-releaseBeta.apk")
        shutil.copy2(built_apk_path, release_target)
        safe_print(f"  Synchronized release bundle: {release_target}")

        readme_path = os.path.join(releases_dir, "README.md")
        if os.path.exists(readme_path):
            try:
                with open(readme_path, "r", encoding="utf-8") as f:
                    readme_content = f.read()
                updated = re.sub(
                    r"(\| \*\*`v1-releaseBeta\.apk`\*\* \|.*?\| )`[A-Fa-f0-9]{64}`( \|)",
                    rf"\g<1>`{sha256_hash}`\g<2>",
                    readme_content,
                )
                if updated != readme_content:
                    with open(readme_path, "w", encoding="utf-8") as f:
                        f.write(updated)
                    safe_print("  Updated SHA-256 checksum in releases/README.md")
            except Exception as ex:
                safe_print(f"  Notice: could not update releases/README.md: {ex}")

    return main_folder_apk


def run_tests():
    """Run full test suite: Flutter Unit/Crypto/Database + Static Analysis."""
    configure_environment()
    safe_print("Running Kioku verification test suites...\n")

    safe_print("--- 1. Flutter Mobile Tests (Crypto, Key Store, Database, Repository, UI) ---")
    ensure_libsodium()
    flutter_test_cmd = f'"{FLUTTER}" test' if os.name == "nt" else f"{FLUTTER} test"
    ok, _ = run_streaming(flutter_test_cmd, timeout=300, cwd=FLUTTER_DIR)
    if not ok:
        safe_print("Flutter tests failed!")
        return False

    safe_print("\n--- 2. Flutter Static Analysis ---")
    flutter_analyze_cmd = f'"{FLUTTER}" analyze --no-fatal-infos' if os.name == "nt" else f"{FLUTTER} analyze --no-fatal-infos"
    ok, stdout, stderr = run_command(flutter_analyze_cmd, timeout=180, cwd=FLUTTER_DIR)
    if stdout:
        for line in stdout.splitlines():
            safe_print(f"    {line}")
    if not ok:
        if stderr:
            for line in stderr.splitlines():
                safe_print(f"    {line}")
        safe_print("Flutter static analysis failed!")
        return False

    safe_print("\nAll Kioku verification and security test suites passed successfully!")
    return True


def install_apk_on_device(target_device, apk_path):
    """Install APK on device, handling signature conflicts (INSTALL_FAILED_UPDATE_INCOMPATIBLE)."""
    if not os.path.exists(apk_path):
        safe_print(f"  Error: APK file not found at {apk_path}")
        return False

    safe_print(f"  Installing APK on {target_device}...")
    ok, stdout, stderr = run_command([ADB, "-s", target_device, "install", "-r", apk_path], timeout=120)
    output = f"{stdout} {stderr}"

    if ok and "Success" in output:
        return True

    # Handle signature or downgrade mismatch by reinstalling cleanly
    if "INSTALL_FAILED_UPDATE_INCOMPATIBLE" in output or "INSTALL_FAILED_VERSION_DOWNGRADE" in output or "signatures do not match" in output:
        safe_print(f"  Signature difference detected on device. Reinstalling {FLUTTER_APP_PACKAGE} cleanly...")
        run_command([ADB, "-s", target_device, "uninstall", FLUTTER_APP_PACKAGE], timeout=30)
        ok_retry, stdout_retry, stderr_retry = run_command([ADB, "-s", target_device, "install", "-r", apk_path], timeout=120)
        if ok_retry and "Success" in (stdout_retry + stderr_retry):
            return True

    safe_print(f"  Install notice: {stderr or stdout}")
    return False


def main():
    parser = argparse.ArgumentParser(description="Start Kioku local diary development and build environment")
    parser.add_argument("--test", action="store_true", help="Run automated test suites and exit")
    parser.add_argument("--codegen", action="store_true", help="Run Drift build_runner code generation and exit")
    parser.add_argument("--build-apk", action="store_true", help="Build Android APK, clean previous builds, and store result in main folder")
    parser.add_argument("--clean", action="store_true", default=True, help="Remove previous APKs before building (default: True)")
    parser.add_argument("--no-clean", action="store_false", dest="clean", help="Do not remove previous APKs before building")
    parser.add_argument("--release", action="store_true", help="Use release mode for building the APK (default is debug)")
    parser.add_argument("--run", action="store_true", help="Run Flutter app interactively with hot reload (default in interactive terminal)")
    parser.add_argument("--install", action="store_true", help="Build and install APK directly to device instead of interactive run")
    parser.add_argument("-d", "--device", default=None, help="Target device ID (e.g. windows, emulator-5554)")
    parser.add_argument("--avd", default=None, help="Specific Android emulator AVD name to launch")
    parser.add_argument("--no-emulator", action="store_true", help="Skip emulator startup (use physical device or desktop)")
    parser.add_argument("--cold-boot", action="store_true", help="Force emulator cold-boot without loading saved snapshots")
    args = parser.parse_args()

    configure_environment()

    if args.test:
        success = run_tests()
        sys.exit(0 if success else 1)

    if args.codegen:
        safe_print("Running code generation...")
        ensure_libsodium()
        pub_cmd = f'"{FLUTTER}" pub get' if os.name == "nt" else f"{FLUTTER} pub get"
        run_streaming(pub_cmd, timeout=120, cwd=FLUTTER_DIR)
        success = ensure_code_generation(force=True)
        sys.exit(0 if success else 1)

    if args.build_apk:
        ensure_libsodium()
        if args.clean:
            safe_print("Removing previous APKs...")
            remove_previous_apks()

        safe_print("Syncing Flutter dependencies...")
        pub_cmd = f'"{FLUTTER}" pub get' if os.name == "nt" else f"{FLUTTER} pub get"
        ok_pub, _ = run_streaming(pub_cmd, timeout=180, cwd=FLUTTER_DIR)
        if not ok_pub:
            pkg_config = os.path.join(FLUTTER_DIR, ".dart_tool", "package_config.json")
            if os.path.exists(pkg_config):
                safe_print("  Dependencies resolved with warnings (continuing build)...")
            else:
                safe_print("ERROR: flutter pub get failed.")
                sys.exit(1)

        ensure_code_generation()

        build_mode = "release" if args.release else "debug"
        safe_print(f"Building {build_mode} APK...")
        build_cmd = f'"{FLUTTER}" build apk --{build_mode}'.strip() if os.name == "nt" else f"{FLUTTER} build apk --{build_mode}".strip()
        ok_build, _ = run_streaming(build_cmd, timeout=900, cwd=FLUTTER_DIR)
        if not ok_build:
            safe_print("ERROR: flutter build apk failed.")
            sys.exit(1)

        apk_name = f"app-{build_mode}.apk"
        apk_path = os.path.join(FLUTTER_DIR, "build", "app", "outputs", "flutter-apk", apk_name)
        if not os.path.exists(apk_path):
            alt_path = os.path.join(FLUTTER_DIR, "build", "app", "outputs", "apk", build_mode, apk_name)
            if os.path.exists(alt_path):
                apk_path = alt_path

        stored_apk = store_and_sync_apk(apk_path, build_mode)
        if not stored_apk:
            sys.exit(1)
        sys.exit(0)

    try:
        ensure_libsodium()

        # 1. Check Android device / launch emulator
        connected_devices = get_connected_devices()
        is_desktop_or_web = bool(
            args.device and any(d in args.device.lower() for d in ["windows", "chrome", "edge", "macos", "linux", "web"])
        )
        skip_emulator = args.no_emulator or is_desktop_or_web
        target_device = args.device

        if not skip_emulator:
            safe_print("[1/3] Checking Android device / emulator...")
            if connected_devices:
                target_device = target_device or connected_devices[0]
                safe_print(f"  Connected and responsive Android device: {', '.join(connected_devices)}")
            elif is_emulator_booting():
                safe_print("  Android emulator is currently booting...")
                target_device = wait_for_device(timeout=90)
                connected_devices = get_connected_devices()
            else:
                available_avds = list_avds()
                chosen_avd = args.avd or (DEFAULT_AVD_NAME if DEFAULT_AVD_NAME in available_avds else (available_avds[0] if available_avds else DEFAULT_AVD_NAME))
                if os.path.exists(EMULATOR) and available_avds:
                    safe_print(f"  Launching emulator '{chosen_avd}'...")
                    emulator_cmd = [EMULATOR, "-avd", chosen_avd, "-gpu", "auto", "-no-snapshot-load"]
                    subprocess.Popen(emulator_cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                    target_device = wait_for_device(timeout=120)
                    connected_devices = get_connected_devices()
                elif os.path.exists(EMULATOR) and not available_avds:
                    safe_print("  Notice: No AVDs found. Connect a physical Android device or pass -d windows.")
                else:
                    safe_print("  Android emulator executable not found. Proceeding with desktop/available devices.")
        else:
            safe_print(f"[1/3] Skipping emulator startup ({'targeting ' + str(args.device) if is_desktop_or_web else '--no-emulator active'}).")

        # 2. Sync dependencies & code generation
        safe_print("[2/3] Syncing Flutter dependencies...")
        pub_cmd = f'"{FLUTTER}" pub get' if os.name == "nt" else f"{FLUTTER} pub get"
        ok_pub, _ = run_streaming(pub_cmd, timeout=120, cwd=FLUTTER_DIR)
        if not ok_pub:
            safe_print("  Warning: flutter pub get encountered warnings or issues.")

        ensure_code_generation()

        # 3. App Execution: Interactive Run or Install Mode
        should_run_interactive = args.run or (not args.install and not args.build_apk)

        if should_run_interactive:
            # Auto-assign target device so Flutter run never halts asking for interactive choice
            active_device = args.device or target_device or (connected_devices[0] if connected_devices else None)
            device_flag = f"-d {active_device}" if active_device else ""
            safe_print(f"[3/3] Launching Flutter app in interactive run mode ({active_device or 'auto'})...")
            safe_print(f"      (Hot reload: press 'r' | Hot restart: press 'R' | Quit: press 'q')\n")

            run_cmd = f'"{FLUTTER}" run {device_flag}'.strip() if os.name == "nt" else f"{FLUTTER} run {device_flag}".strip()
            try:
                subprocess.run(run_cmd, cwd=FLUTTER_DIR, shell=True)
            except KeyboardInterrupt:
                pass
            safe_print("\nFlutter session ended.")
        else:
            # Install mode
            if connected_devices:
                active_device = args.device or connected_devices[0]
                build_mode = "release" if args.release else "debug"
                safe_print(f"[3/3] Building {build_mode} APK for device ({active_device})...")
                build_cmd = f'"{FLUTTER}" build apk --{build_mode}'.strip() if os.name == "nt" else f"{FLUTTER} build apk --{build_mode}".strip()
                ok_build, _ = run_streaming(build_cmd, timeout=900, cwd=FLUTTER_DIR)
                if not ok_build:
                    safe_print("  ERROR: flutter build apk failed.")
                    sys.exit(1)

                apk_name = f"app-{build_mode}.apk"
                apk_path = os.path.join(FLUTTER_DIR, "build", "app", "outputs", "flutter-apk", apk_name)
                if not os.path.exists(apk_path):
                    alt_path = os.path.join(FLUTTER_DIR, "build", "app", "outputs", "apk", build_mode, apk_name)
                    if os.path.exists(alt_path):
                        apk_path = alt_path
                store_and_sync_apk(apk_path, build_mode)
                installed = install_apk_on_device(active_device, apk_path)
                if installed:
                    safe_print(f"  Launching {FLUTTER_APP_PACKAGE} on {active_device}...")
                    run_command([ADB, "-s", active_device, "shell", "am", "force-stop", FLUTTER_APP_PACKAGE], check=False)
                    time.sleep(1)
                    run_command([ADB, "-s", active_device, "shell", "am", "start", "-n", f"{FLUTTER_APP_PACKAGE}/{FLUTTER_APP_ACTIVITY}"], check=False)
                else:
                    safe_print(f"  Installation failed on {active_device}. Run directly with: python start.py --run -d {active_device}")
            else:
                safe_print("[3/3] No Android device connected for APK installation. Use: python start.py --run -d windows")

    except KeyboardInterrupt:
        safe_print("\nStopping services...")
    except Exception as ex:
        safe_print(f"\nUnexpected error in start.py: {ex}")
    finally:
        safe_print("All stopped.")


if __name__ == "__main__":
    main()
