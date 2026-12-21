# MyMusee Website

Static landing and download website for **MyMuse** (Android & Windows), styled in MyMuse's original warm espresso + coral identity with live Warm Dark / Warm Light switching.

## Included real downloads

- `downloads/MyMuse-1.0.0-arm64-v8a.apk` (`22.9 MB` — recommended for modern Android phones)
- `downloads/MyMuse-1.0.0-armeabi-v7a.apk` (`20.2 MB` — older 32-bit Android phones)
- `downloads/MyMuse-1.0.0-x86_64.apk` (`24.1 MB` — emulators / x86_64)

## Adding the Windows installer once built

After enabling Developer Mode and Visual Studio's *C++ CMake tools for Windows*, run:

```powershell
flutter build windows --release
iscc windows\installer\mymuse.iss
```

Copy `build\installer\MyMuse-Setup-1.0.0-x64.exe` into `MyMusee Website\downloads\` and swap the Windows card button in `index.html` to a direct `<a href="downloads/MyMuse-Setup-1.0.0-x64.exe" download>`.

## Preview locally

```powershell
cd "d:\MyMusee\MyMusee\MyMusee Website"
python -m http.server 8090
```

Then open http://localhost:8090 in your browser.
