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

## Public distribution outside the Mac App Store

1. Build from a tagged, reviewed source revision. Use a separate checkout
   and a **Developer ID Application** certificate. Run
   `SIGNING_MODE=distribution make app`. This enables a secure timestamp.
2. Verify the signed app, submit an archive to Apple's notary service, review
   the result, staple the ticket to the app and validate it. Repackage the
   stapled app and test Gatekeeper on a clean Mac. The build script stops
   after signing and local verification.
3. A public certificate identifies its holder. Decide who will be the public
   signer before uploading. Keep the same distribution identity for updates.
4. Publish license notices and equivalent access to the exact corresponding
   source, including modifications, build scripts and applicable model sources,
   alongside the binary. Preserve availability for as long as required.

References include Apple's [code signing requirements](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements),
[notarization guide](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)
and [GPL section 6](https://www.gnu.org/licenses/gpl-3.0.html#section6).
