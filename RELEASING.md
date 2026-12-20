<!-- Maintainer notes. Contributors don't need any of this. -->

# Releasing Mackify

Releases are built by [GitHub Actions](.github/workflows/release.yml). Pushing a tag such as `v1.2.0` builds the app, signs it with a Developer ID certificate, notarizes and staples it, and publishes a GitHub Release with a DMG, a ZIP and SHA-256 checksums. The version number comes from the tag. Tags with a suffix, like `v1.2.0-beta.1`, are published as pre-releases.

```sh
git tag v1.2.0
git push origin v1.2.0
```

You can also run the **Release** workflow manually from the Actions tab to get a signed, notarized build as a workflow artifact without publishing a release.

## Required repository secrets

Add these under **Settings › Secrets and variables › Actions** (or with `gh secret set <NAME>`):

| Secret | What it is |
| --- | --- |
| `APPLE_TEAM_ID` | Your 10-character Apple Developer Team ID ([Membership details](https://developer.apple.com/account#MembershipDetailsCard)). |
| `DEVELOPER_ID_CERTIFICATE_P12` | Your **Developer ID Application** certificate *and its private key*, exported as a `.p12` file and base64-encoded. |
| `DEVELOPER_ID_CERTIFICATE_PASSWORD` | The password you set when exporting the `.p12`. |
| `NOTARY_KEY_P8` | An App Store Connect API key (`AuthKey_XXXXXXXXXX.p8`), base64-encoded. |
| `NOTARY_KEY_ID` | The Key ID of that API key. |
| `NOTARY_ISSUER_ID` | The Issuer ID shown above the list of API keys. |

**Developer ID certificate.** If you don't have one yet, create it in Xcode under **Settings › Accounts › Manage Certificates › + › Developer ID Application** (this needs the Account Holder role). Then, in Keychain Access, find the *Developer ID Application* certificate under **My Certificates**, right-click it and choose **Export** to save a `.p12` with a password. Encode it with:

```sh
base64 -i DeveloperID.p12 | pbcopy
```

**Notary API key.** In [App Store Connect › Users and Access › Integrations › App Store Connect API](https://appstoreconnect.apple.com/access/integrations/api), create a team key with the **Developer** role and download the `.p8` file (you can only download it once). Encode it with:

```sh
base64 -i AuthKey_XXXXXXXXXX.p8 | pbcopy
```
