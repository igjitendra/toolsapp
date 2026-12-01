# Android Build, Native Packaging & Play Store Release (`docs/ANDROID_BUILD_RELEASE.md`)

Step-by-step specification for building **ProCscTools** (`com.procsctools.toolsapp`) on Android (`minSdk 24+`) with R8 minification and bundled native engines.

---

## 1. Automated CI Pipeline (`.github/workflows/build-apk.yml`)

GitHub Actions automates every Android release APK on pushes to `toolsapp/main`:
1. Runs `dart analyze && dart test` inside `pro_csc_tools/packages/pro_csc_core/`.
2. Runs `flutter create . --platforms=android,ios,macos,linux --project-name toolsapp --org com.procsctools`.
3. Injects tracked native Android source & ProGuard rules:
   - Copies `android_native/kotlin/com/procsctools/toolsapp/*.kt` → `android/app/src/main/kotlin/com/procsctools/toolsapp/`
   - Appends `android_native/proguard-rules.pro` → `android/app/proguard-rules.pro`
4. Patches `AndroidManifest.xml`:
   - `android:label="ProCscTools"`
   - `<uses-permission android:name="android.permission.INTERNET"/>`
   - `<uses-permission android:name="android.permission.CAMERA"/>`
5. Patches `android/app/build.gradle.kts`:
   - Sets `minSdk = 24`
   - Configures `lint { checkReleaseBuilds = false; abortOnError = false }` & disables `lintVital*` tasks across subprojects (`camera_android_camerax` compatibility)
   - Sets `packaging { jniLibs { useLegacyPackaging = true; pickFirsts += "lib/**/libc++_shared.so" } }` (prevents `.so` collision between `pdfrx` PDFium & OpenCV 4.12.0)
   - Enables `isMinifyEnabled = true` + `proguard-rules.pro` under `buildTypes.release`
   - Adds native dependencies: `org.opencv:opencv:4.12.0`, `com.tom-roush:pdfbox-android:2.0.27.0`, `com.google.mlkit:text-recognition:16.0.1`, `com.google.zxing:core:3.5.3`, `kotlinx-coroutines-android:1.10.2`
6. Runs `flutter pub get`, `dart run flutter_launcher_icons` (`adaptive_icon_background: "#991B1B"`), `flutter analyze --no-fatal-infos`, `flutter build apk --release`, and uploads **`ProCscTools-APK`**.

---

## 2. Production Keystore & Play Store App Bundle (`.aab`)

*(CI currently signs release APKs with debug key for fast test sideloading; production Play Store publishing MUST configure upload keystore signing.)*

1. Store `upload-keystore.jks` & `key.properties` outside git (via GitHub Encrypted Secrets `ANDROID_KEYSTORE_BASE64`, `KEY_ALIAS`, `KEY_PASSWORD`, `STORE_PASSWORD`).
2. Configure `signingConfigs.create("release")` in Gradle injection script when secrets are present.
3. Build Play Store App Bundle (splits native OpenCV/PDFium ABIs cleanly per phone instead of 108 MB fat APK!):
   ```bash
   flutter build appbundle --release
   ```
   Or split per-ABI APKs for smaller direct downloads:
   ```bash
   flutter build apk --release --split-per-abi
   ```

---

## 3. R8 & Native Runtime Verification Checklist

Before publishing any `.apk` or `.aab` to operators:
- [ ] Verify OpenCV native `.so` loads cleanly (`OpenCVLoader.initLocal() == true` in `DocVision.kt`).
- [ ] Verify `DocModel.kt` loads `assets/models/docaligner_lc100.onnx` via `FlutterInjector` under R8 release minify.
- [ ] Verify `PDFBoxResourceLoader.init(applicationContext)` runs in `MainActivity.onCreate` without missing glyph/cmap crashes under R8.
- [ ] Verify ML Kit offline OCR (`NativePdfEngine.ocrPdf`), AES-256 `setPassword`, and live CameraX YUV `detectLiveYuv` work on Android 10–15 devices.
