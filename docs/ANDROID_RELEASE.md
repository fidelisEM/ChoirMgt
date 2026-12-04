# Android release builds

Release builds must be signed with the app's own upload key. Without it the
build stops; it never falls back to the debug key. Debug builds need nothing,
and install beside the release app as `com.choirmanagement.app.debug`.

The application ID is `com.choirmanagement.app`. Google Play does not allow it
to change after the first upload.

## 1. Make the upload key (once)

If the app has already been uploaded to Google Play, use the key it was
uploaded with. Do not make a new one.

    keytool -genkeypair -v -keystore upload-keystore.jks -keyalg RSA \
      -keysize 2048 -validity 10000 -alias upload

Keep the file and its passwords somewhere safe, with a backup, outside the
repository. Git ignores `*.jks` and `key.properties`; never commit either.

## 2. Build on your computer

Copy the keystore to `android/upload-keystore.jks` and create
`android/key.properties`:

    storeFile=upload-keystore.jks
    storePassword=...
    keyAlias=upload
    keyPassword=...

A relative `storeFile` is read from the `android/` folder. In this file a
backslash is an escape character, so write `\\` for a backslash in a password.

Then build, passing the same `--dart-define` values as for the web:

    flutter build appbundle --release --dart-define=ENVIRONMENT=production \
      --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...

The bundle is `build/app/outputs/bundle/release/app-release.aab`.

## 3. Build on GitHub Actions

Under **Settings > Secrets and variables > Actions**, add these secrets:

| Secret | Value |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | output of `base64 -w0 upload-keystore.jks` |
| `ANDROID_KEYSTORE_PASSWORD` | the keystore password |
| `ANDROID_KEY_ALIAS` | `upload` |
| `ANDROID_KEY_PASSWORD` | the key password (for a keystore made as above, usually the same) |

`ci.yml` and `release.yml` write the keystore and `key.properties` from them
before building. If one is missing, the job stops and names it. Backslashes in
a password are not supported here.

## Versions

The version name and code come from `version:` in `pubspec.yaml`
(`1.0.0+1` is name 1.0.0, code 1). Google Play needs a higher code for every
upload.
