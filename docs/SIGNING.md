# Signing and updates

macOS evaluates a signed app's designated requirement when deciding whether
a new build has the same identity as a previous one. An ad hoc build is tied
to its specific contents. A certificate-based identity can survive changes
to the executable. macOS retains control over the actual permission grants.

## Local development

Use an Apple Development certificate with its private key in your keychain.
Quit Tiny Voice, then run `make app`. Keep using the same bundle identifier
(`local.tinyvoce.beam8`), team, signing method and installation path. The
script signs a staged bundle with hardened runtime and audio input enabled.
It verifies the signature and checks both builds' designated requirements
before replacing an existing certificate-signed build.

When multiple identities are available, run `security find-identity -v -p codesigning`
privately and use `SIGNING_IDENTITY=<fingerprint> make app`, substituting the
40-character fingerprint. Keep identity output, signing credentials and
development-signed apps out of commits, issues and public downloads.

To compare two signed copies without launching them, run

```sh
bash script/check_identity.sh "/path/to/old/Tiny Voice.app" "dist/Tiny Voice.app"
```

A passing check establishes signature compatibility. It does not exercise
Microphone or Accessibility. Test both on the same Mac after an update.

## Switching signatures

The build fails if no suitable development certificate is available.
`SIGNING_MODE=adhoc make app` explicitly chooses a temporary local signature.
Use a separate checkout for temporary builds so you keep the signed build.

On an intentional migration, quit the previous app and move the old bundle
out of `dist` before rebuilding. Open the new copy. In **System Settings →
Privacy & Security**, check Microphone and Accessibility for that copy.
If Accessibility still points to an old copy, remove that entry and add the
new one. Relaunch the app if prompted. Changing identity or moving from
development to public distribution can require fresh consent.

## Package the standard edition

The release script always bundles the four-language starter pack and Sparkle.
It uses its own staging directory. The development-signed preview stays separate from
the development app in `dist`. Run the following in a Git clone with a
GitHub origin. For a fork, set `TV_REPOSITORY=owner/repository` explicitly.

### One-time setup

Run these commands on the maintainer's Mac. Keep the same Sparkle key and
Apple distribution identity across releases. A public certificate identifies
its holder. Keep a secure backup of both signing keys outside the repository.

```sh
./script/sparkle.sh
.build/sparkle/bin/generate_keys --account local.tinyvoce.beam8
```

Sparkle stores the private key in the login keychain. The build looks up
only its public key. An independent fork should change the bundle identifier,
update URL and keychain account before generating its own key.

### Local rehearsal

```sh
TV_REPOSITORY=owner/repository ./script/build_and_run.sh --test-package
./script/release.sh preview
```

Replace `owner/repository` with the GitHub project path. The first command
launches a separate test bundle, disables network update checks and transcribes
a synthetic sentence. Use an Apple Development identity for the local preview.
Hardened runtime
requires a matching team for the app and Sparkle. This produces a **LOCAL-PREVIEW** disk image and a SHA-256 checksum. The
script mounts it read-only, verifies the app signature and compares it with
the staged bundle. The preview identifies the developer. Never upload it or use it for updates.

### Public distribution outside the Mac App Store

1. Obtain a **Developer ID Application** certificate and private key on the
   release Mac. Ensure the signing identity is valid. Select it with
   `SIGNING_IDENTITY` if multiple distribution identities are available.
2. Run `xcrun notarytool store-credentials TinyVoice` in a local terminal.
   Enter Apple credentials only in the interactive prompts. Use
   `NOTARY_PROFILE` to select an existing profile instead.
3. Increase the marketing version and numeric build in
   `script/build_and_run.sh`. Commit, test and review the exact source to publish.
   Run `./script/release.sh distribution`. This contacts Apple. It signs
   the nested Sparkle code and app, notarizes and staples the app, builds
   the disk image, signs and notarizes it, then validates the mounted app.
   Check Gatekeeper on a fresh Mac before publishing.
4. The script generates a signed Sparkle feed, verifies the feed and archive
   signatures, and includes a source ZIP, commit identifier and checksums.
   Upload the complete contents of the resulting `assets` directory together
   to a GitHub release tagged `v<marketing-version>` at the recorded commit.
   Make it the latest stable release so the feed URL resolves to its
   `appcast.xml`. For subsequent versions, test an update from the last
   stable release. Keep all required notices and corresponding source
   (including build scripts and applicable model sources) available.

Sparkle asks permission for automatic checks on the second launch. The
waveform menu also allows manual checks. Under **Automatic updates**, users
can enable automatic installation once scheduled checks are on. Sparkle
stores both preferences. The app preserves these choices on launch. The app
requires signed feeds bound to its bundle identifier and verifies signed
downloads before extraction. No background service hosts an update catalog.

See Apple's [Developer ID guide](https://developer.apple.com/help/account/certificates/create-developer-id-certificates/),
[code signing requirements](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements)
and [notarization guide](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution),
the [Sparkle documentation](https://sparkle-project.org/documentation/)
and [GPL section 6](https://www.gnu.org/licenses/gpl-3.0.html#section6).

### Cloud-managed Developer ID in Xcode

The standard edition can also be distributed through Xcode's cloud signing
workflow. Sign into Xcode with an Apple Developer team authorized to use
cloud-managed Developer ID, then set up the local Apple Development identity
and Sparkle key described above. Keep the same commit and signing key through
the entire process.

```sh
./script/release.sh cloud-submit
# After Apple has accepted the submission, use the directory printed above.
./script/release.sh cloud-export .build/cloud.XXXXXX
```

The first command signs a local staging build, creates an Xcode archive,
then requests Developer ID signing and notarization through Xcode. Export
can be retried while Apple processes the submission. It verifies the signed
app and stapled ticket in the extracted ZIP and mounted disk image. The
cloud-managed key signs the application. The outer DMG is unsigned in this
workflow. The ZIP is used for signed Sparkle updates in both distribution
workflows. Verify the SHA-256 checksums before publishing.

Keep the private submission directory, Xcode logs, certificates and keychain
material off GitHub. See [Apple's cloud signing guide](https://developer.apple.com/help/account/certificates/cloud-managed-certificates/).
