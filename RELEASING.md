# Releasing Hap Cutter

How official releases are built, signed, notarized and published, and how installed copies get updates. This is for the maintainer; to build and run Hap Cutter yourself, see [Building from source](README.md#building-from-source).

## How it fits together

| Piece | What it does |
|---|---|
| `VERSION` | The version number, e.g. `0.2`. The build number is the git commit count, so every build gets a higher one. |
| `CHANGELOG.md` | One `## <version>` section per release. It becomes the GitHub release notes and the notes in the in-app update window. |
| `scripts/build-app.sh --release` | Builds the app and signs it with your Developer ID. Apple notarizes it, and the result is stapled and packed as `build/Hap Cutter <version>.dmg` and `.zip`. |
| `scripts/publish-release.sh` | Creates the GitHub release with the .dmg, the .zip and the FFmpeg source, then updates the update feed. |
| `docs/appcast.xml` | The [Sparkle](https://sparkle-project.org) update feed. GitHub Pages serves it at `https://clembie.github.io/hap-cutter/appcast.xml`, and installed copies check it for new versions. |

Installed copies download updates as the .zip from GitHub Releases. Before installing one, they check its signature against the public key built into the app.

## One-time setup

You need all four on the Mac you release from:

1. **A Developer ID Application certificate** in your login keychain.
   - **Getting one:** Xcode → Settings → Accounts → Manage Certificates → **+** → Developer ID Application.
   - **On another Mac:** export it from Keychain Access as a .p12 and import it on the new Mac.
2. **Notarization credentials** stored under the profile name `hapcutter`:
   ```sh
   xcrun notarytool store-credentials hapcutter --apple-id <your Apple ID> --team-id <team ID>
   ```
   It asks for an app-specific password, which you create at [account.apple.com](https://account.apple.com) → Sign-In and Security → App-Specific Passwords.
3. **The Sparkle update-signing key**, kept in the login keychain under the account `hapcutter`. It was created once with `generate_keys --account hapcutter`, and its public half is `SPARKLE_PUBLIC_KEY` in `scripts/build-app.sh`. To use it on another Mac, import your backup (see [The update-signing key](#the-update-signing-key)).
4. **Tools:**
   - The GitHub CLI (`brew install gh`, then `gh auth login`).
   - A built ffmpeg: run `./scripts/build-ffmpeg.sh` once.
   - Sparkle's tools. `swift package resolve` fetches them into `.build/artifacts/sparkle/Sparkle/bin/`.

## Making a release

1. Set the new version in `VERSION`.
2. Add a `## <version>` section to the top of `CHANGELOG.md`.
   - Lines starting with `- ` become a list.
   - `**bold**` and `` `code` `` work.
3. Run the tests against the ffmpeg that ships: `HAPCUTTER_FFMPEG_DIR=build/ffmpeg/bin swift test`. Don't release if anything fails.
4. Commit and push.
5. Run `./scripts/build-app.sh --release`. It takes about 10 minutes, mostly waiting for Apple to notarize the app and then the .dmg.
6. Run `./scripts/publish-release.sh` in your own terminal. Its last step uses `git push`.

The publish script checks that:
- the .dmg is notarized,
- the built app's version matches `VERSION`,
- there are no uncommitted changes,
- the commit is on GitHub,
- and the .zip is downloadable before it points the feed at it.

### Publishing as a draft first

To look over the release before anyone can download it:

```sh
./scripts/publish-release.sh --draft     # creates a draft release; the feed is left alone
# check it on GitHub, then click "Publish release"
./scripts/publish-release.sh --appcast   # now point the update feed at it
```

### Checking a release

- Download the .dmg from the release page, open it, install the app and launch it. Expect only the "downloaded from the internet" prompt.
- In an older installed version, choose **Hap Cutter → Check for Updates…**. It should offer the new version.

## The update-signing key

Every update is signed with the private key in your keychain (account `hapcutter`). Installed copies only accept updates signed with that key.

**If the key is lost, existing installs can't be updated any more.** Their users would have to download a new version by hand. Keep a backup somewhere safe, such as a password manager:

```sh
# Export (then store the file safely and delete it)
.build/artifacts/sparkle/Sparkle/bin/generate_keys --account hapcutter -x hapcutter-sparkle-key.txt

# Import on another Mac
.build/artifacts/sparkle/Sparkle/bin/generate_keys --account hapcutter -f hapcutter-sparkle-key.txt
```

The first time `sign_update` uses the key, macOS asks for keychain access. Choose **Always Allow**.

## Reusing this setup in another app

The same arrangement works for any Mac app distributed outside the App Store:

1. Copy the scripts.
2. Give the app its own Sparkle key, e.g. `generate_keys --account <appname>`. Having one key per app limits the damage if a key leaks.
3. Put the new public key and the feed URL in `build-app.sh`.
4. Turn on GitHub Pages for the repo, using the `main` branch and the `/docs` folder.

The same applies to a fork of Hap Cutter that publishes its own releases. Otherwise, copies built from the fork would keep checking this repo's update feed.
