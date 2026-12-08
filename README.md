# Weebill-S Joy-Con

A cross-platform **Flutter** app (**macOS, Windows, Linux, iOS, Android**) that lets you connect a **single Nintendo Switch Joy-Con (Left or Right, held vertically one-handed)** to control a **Zhiyun Weebill-S** camera gimbal over Bluetooth Low Energy (BLE).

It includes:
- **Direct Weebill-S BLE control** over GATT service `0xFEE9` with CRC-16/XMODEM framing (`0x24 0x3C`)
- **Single Joy-Con one-handed ergonomics** (automatic Left/Right detection, stick orientation calibration, deadzone + exponential curve, Speed Tiers, Roll modifier)
- **Motion Paths & Keyframes** — capture pose keyframes (`A → B → C...`) with custom **Cubic Bézier & Ease Speed Curves**, hold durations, loop/ping-pong/reverse playback, OR record live Joy-Con paths at 20 Hz with speed-ramp time-remapping
- **Interactive button remapping & stick response curves** (supporting normalized gamepad buttons, raw OS key fallback, Expo slider, and live Bézier stick curves)
- **Built-in Virtual Gimbal Simulator** (`WEEBILL S_DEMO`) so you can test your Joy-Con controls, motion paths, and telemetry without physical gimbal hardware
- **On-screen touch/mouse reticle fallback** and a live TX/RX BLE packet diagnostic log

---

## Disclaimer

> **Unofficial Project & Hardware Safety Warning**
>
> - **No Affiliation:** This is an unofficial, independent open-source project and is **not** affiliated with, endorsed by, or sponsored by **Zhiyun** (Guilin Zhishen Information Technology Co., Ltd.) or **Nintendo Co., Ltd.** All product names, logos, and trademarks (`Zhiyun`, `Weebill-S`, `Nintendo Switch`, `Joy-Con`) are the property of their respective owners.
> - **Reverse-Engineered Protocol:** The BLE control implementation relies on community-documented reverse engineering rather than an official Zhiyun SDK. Command opcodes and behavior may vary across gimbal firmware versions.
> - **Physical Hardware Risk:** This software directly actuates motorized camera stabilizer hardware. Always test new motion paths, speed curves, or firmware quirk settings in **Virtual Gimbal Simulator Mode (`WEEBILL S_DEMO`)** or **without a camera mounted** first, keep hands and cables clear of moving axes, and keep the physical emergency/power switch accessible.
> - **At Your Own Risk:** Use of this software is strictly **at your own risk**. The software is provided **"AS IS"**, without warranty of any kind, express or implied (see [LICENSE](LICENSE)).

---

## Prebuilt Releases

Prebuilt desktop and Android packages are published automatically on the [GitHub Releases](https://github.com/antonioalvaro/Zhiyun-Control/releases) page for tagged versions:

- `weebill-joycon-android.apk` — Android release APK
- `weebill-joycon-macos.zip` — macOS `.app` bundle (unsigned; right-click → Open or clear quarantine if Gatekeeper prompts)
- `weebill-joycon-windows-x64.zip` — Windows x64 release bundle
- `weebill-joycon-linux-x64.tar.gz` — Linux x64 release bundle
- `SHA256SUMS.txt` — SHA-256 checksums for all release archives

*(iOS builds require local Xcode code signing and are not included in unsigned CI releases; follow Quick Start below to build for iOS.)*

---

## Quick Start (First Time Setup)

Requires **Flutter `>=3.35.0`** and **Dart `>=3.9.0`**.

1. **Generate platform runner folders (`ios`, `android`, `macos`, `windows`, `linux`) and install packages:**
   ```bash
   chmod +x scripts/bootstrap_platforms.sh
   ./scripts/bootstrap_platforms.sh
   ```
   *(Or run `flutter create . --platforms=ios,android,macos,windows,linux && flutter pub get` manually.)*

2. **Apply BLE permissions for your target platform(s):**
   - **Android**: copy permissions from [platform_config/android_permissions.xml](platform_config/android_permissions.xml) into `android/app/src/main/AndroidManifest.xml` (above `<application>`).
   - **iOS & macOS**: copy keys from [platform_config/apple_info_plist_keys.xml](platform_config/apple_info_plist_keys.xml) into `ios/Runner/Info.plist` and `macos/Runner/Info.plist`.
   - **macOS Sandbox Entitlements**: copy `<key>com.apple.security.device.bluetooth</key><true/>` from [platform_config/macos_entitlements.xml](platform_config/macos_entitlements.xml) into `macos/Runner/DebugProfile.entitlements` and `macos/Runner/Release.entitlements`.
   - **Linux**: install BlueZ / udev development headers before building:
     ```bash
     sudo apt-get install -y libdbus-1-dev libudev-dev
     ```
   - **Windows**: uses WinRT BLE and Windows.Gaming.Input out of the box (no extra manifest edits required).

3. **Run static checks & tests:**
   ```bash
   flutter analyze
   flutter test
   ```

4. **Run the app:**
   ```bash
   flutter run -d macos    # or windows / linux / ios / android
   ```

---

## Connecting Your Joy-Con & Weebill-S

### 1. Pair Your Single Joy-Con to Your OS
- Hold the small circular **Sync** button on the Joy-Con's inner rail until the green LEDs begin flashing back and forth.
- Open your device's **System Bluetooth Settings** (macOS, Windows, Linux, iOS 16+, or Android) and pair **Joy-Con (L)** or **Joy-Con (R)**.
- Open the **Connect** tab in this app and press any button (or tap **Refresh**). The app auto-detects Left vs. Right Joy-Cons.

### 2. Connect to the Weebill-S Inside the App
- Power on your **Weebill-S** (do **not** pair it in OS Bluetooth settings — BLE apps connect directly).
- In the **Connect** tab, tap **Scan for Weebill-S** and tap **Connect** on your gimbal.
- Want to test without the gimbal nearby? Toggle **Virtual Gimbal Simulator Mode** or tap **Try Demo Simulator** on the Control tab.

---

## One-Handed Single Joy-Con Default Controls

Hold the single Joy-Con **vertically** in one hand:

### Right Joy-Con (R) — Default Bindings
| Input | Action |
| :--- | :--- |
| **Thumbstick** | Pan (X) & Tilt (Y) |
| **Hold `R` + Stick X** | **Roll** (temporarily mutes Pan) |
| **Hold `ZR`** | **Precision Mode** (35% speed while held) |
| **`X` (Top face)** | Mode: Pan Follow (`PF`) |
| **`A` (Right face)** | Mode: Follow (`F`) |
| **`B` (Bottom face)** | Mode: Lock (`L`) |
| **`Y` (Left face)** | Mode: `POV` |
| **`R3` (Stick Press)** | **Recenter** gimbal |
| **`+` (Plus)** | Cycle Speed Tier (`Precision` → `Normal` → `Fast`) |
| **`Home`** | Mode: Vortex (`V`) |

### Left Joy-Con (L) — Default Bindings
| Input | Action |
| :--- | :--- |
| **Thumbstick** | Pan (X) & Tilt (Y) |
| **Hold `L` + Stick X** | **Roll** (temporarily mutes Pan) |
| **Hold `ZL`** | **Precision Mode** (35% speed while held) |
| **`▲` Up** | Mode: Pan Follow (`PF`) |
| **`▶` Right** | Mode: Follow (`F`) |
| **`▼` Down** | Mode: Lock (`L`) |
| **`◀` Left** | Mode: `POV` |
| **`L3` (Stick Press)** | **Recenter** gimbal |
| **`-` (Minus)** | Cycle Speed Tier (`Precision` → `Normal` → `Fast`) |
| **`Capture`** | Mode: Vortex (`V`) |

Every action (including `Boost`, `Roll - / +`, `Go Mode`, `Cycle Mode`, `Motion: Add Keyframe`, `Motion: Record / Stop Path`, and `Motion: Play / Stop Path`) can be interactively remapped on the **Mapping** tab.

---

## Recording & Reproducing Motion Paths / Keyframes

Open the **Paths** tab (or use the Quick Motion card on the **Control** tab):

### Keyframe Sequences (`A → B → C...`)
1. Aim the gimbal with your Joy-Con (or touch reticle) and tap **Capture Current Pose** (or press a mapped **Add Keyframe** Joy-Con button) to save Point A, Point B, Point C, etc.
2. Adjust per-keyframe **Transition Duration** (`0.5s – 30s`), **Hold / Dwell Time** (`0s – 15s`), **Speed Curve** (`Linear`, `Ease`, `Ease In`, `Ease Out`, `Ease In-Out`, `Cinema S`, `Expo Ramp`, `Gentle Feather`, `Whip Snap`, `Overshoot`, or tap **Edit Bézier** to drag control handles `P1 / P2` with a live speed-ramp overlay), or reorder / preview individual poses with **Go To**.
3. Choose **Once**, **Loop**, or **Ping-Pong**, set **Playback Speed** (`0.25x – 2.0x`), toggle **Speed Envelope** on the timeline preview, and tap **Play** or **Reverse**.

### Live Path Recording
1. Tap **Record Live Path** (or **REC Path** on Control, or a mapped Joy-Con button).
2. Perform any camera move with your Joy-Con; the app captures samples at 20 Hz.
3. Tap **Stop Recording**, preview the 3-axis timeline curve, shape playback timing with a **Path Speed Ramp (Time-Remap Bézier)**, replay it (forward, reverse, loop, ping-pong), or tap **Convert to Keyframes** to turn the take into editable waypoints.

### Joy-Con Stick Speed Curves
Open **Mapping → Stick & Speed Tuning** and switch **Stick Response Curve Mode** to **Bézier Speed Curve** to choose a preset (`Linear`, `Cinema Feather`, `Precision Expo`, `Ease In-Out`, `Sport Snappy`) or drag custom `P1 / P2` handles while watching your live Joy-Con stick dot move along the curve.

### Drive Modes & Safety
- **Angles (`0x06–08`)** (default for keyframes): drives exact Pan/Tilt/Roll target angles smoothly.
- **Velocity (`0x01–03`)** (default for live recorded paths): replays continuous joystick velocity commands.
- **Safety Override**: Moving the Joy-Con thumbstick past `35%` (when enabled) or tapping **STOP** immediately cancels playback and sends neutral stop packets.
- **Export / Import**: Motion programs persist automatically via `shared_preferences` and can be shared via **Copy JSON** / **Import JSON**.

---

## Troubleshooting & Firmware Quirks

- **Thumbstick is rotated 90° on my OS:**
  Some operating systems rotate a solo Joy-Con's stick axes by 90°. Go to **Connect → Stick Orientation Calibration**, push the thumbstick straight **UP**, and tap **Calibrate UP** (or cycle **Rotate 90°**).
- **Pan and Roll axes are swapped on my Weebill-S:**
  Open **Mapping → Protocol Quirks & BLE Packet Log** and toggle **Swap Pan / Roll Velocity Opcodes (0x02 ↔ 0x03)**.
- **Recenter doesn't move the gimbal on my firmware:**
  Switch **Recenter Command Method** between `0x21 Center Point` and `Set 0° Angles`.
- **Gimbal drifts slightly after releasing stick:**
  Increase **Deadzone** slightly on the **Mapping** tab (default is `12%`). The app automatically transmits two consecutive neutral (`2048`) stop packets whenever an axis returns to zero.

---

## Protocol Reference

This app implements the Zhiyun Weebill-S BLE protocol reverse-engineered by the community (notably [Peter-Maguire/bleebil](https://github.com/Peter-Maguire/bleebil)):
- **GATT Service**: `0000fee9-0000-1000-8000-00805f9b34fb`
- **Write Characteristic**: `d44bc439-abfd-45a2-b575-925416129600`
- **Notify Characteristic**: `d44bc439-abfd-45a2-b575-925416129601`
- **Framing**: Magic `0x24 0x3C`, LE payload length, `0x18 0x12`, rolling sequence byte `1..255`, direction `0x01`, command ID, payload, and little-endian **CRC-16/XMODEM**.

---

## License

Licensed under the [MIT License](LICENSE).
