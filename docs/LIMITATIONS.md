# What Apple's platform allows, and what this module therefore doesn't do

Each item below is a limit of Apple's public Apple Music API or of MusicKit for
Android, not a missing piece of this module. The UI hides the affected controls
or explains the limit; it never shows a control that does nothing.

## Playback

| Topic | Status |
| --- | --- |
| Full-length playback | Only through Apple's MusicKit SDK, with an active subscription, on a physical device. |
| Previews | The module never uses preview URLs as a substitute for full tracks. |
| Radio stations | **Browsable, not playable.** Apple's Android SDK has no station item type. Radio says so. |
| Library-only songs (uploaded or matched, without a catalogue ID) | Not playable. The SDK plays catalogue IDs; such rows show as unavailable. |
| Audio quality (Lossless, Hi-Res Lossless, Dolby Atmos) | **Not selectable and not readable.** The SDK chooses the stream and doesn't report it. Mochy shows which formats Apple *offers* for a song (catalogue `audioVariants`) and what Android reports about the output device, and never claims that a format is playing. |
| Sound Check, crossfade, EQ | Not offered by the SDK to third-party apps. |
| Downloads and offline playback | Not available to third-party apps. Mochy doesn't download or cache Apple audio. |
| Queue insertion and editing | Uses Apple's own queue calls when the bundled SDK has them (checked at runtime). Otherwise Mochy rebuilds the queue, and the current song resumes from the same position after a short pause. The queue sheet explains this. |
| Audio focus and headphone unplug | Handled by Apple's SDK itself (found in its bytecode); Mochy doesn't duplicate them. |
| Emulators | MusicKit playback needs a physical device with the Apple Music app. |
| CPU ABIs | Limited to the native libraries Apple ships in the AAR. |

## Library and playlists (Apple Music API)

| Action | Possible? |
| --- | --- |
| Create a playlist (name, description) | Yes |
| Add songs to a library playlist created through the API | Yes |
| Rename, delete, reorder or remove songs from playlists | **No.** Apple's API has no endpoints for these. |
| Add songs, albums and playlists to the library | Yes |
| Remove items from the library | **No** (no public endpoint). |
| Favourite (love) songs, albums and playlists | Yes, using ratings (`value: 1`); removal deletes the rating. |
| Favourite or follow artists | **No** public endpoint. |
| A "Favourites" list of loved items | **No** list endpoint. Library shows Heavy Rotation instead. |

## Lyrics

Apple doesn't provide lyrics to third-party apps through its public API.
`hasLyrics` only says that Apple has lyrics for its own apps. Mochy ships
`NoLyricsSource`, shows "Lyrics aren't available", and never generates or
guesses synced lyrics. A licensed provider can be plugged in (see INTEGRATION.md).

## Sign-in

* Apple's Android sign-in opens the **Apple Music app**, so it has to be installed.
  Mochy never asks for an Apple Account password.
* Apple decides subscription eligibility. Mochy shows the result
  (no subscription or expired) and links to the Apple Music app.
* Music User Tokens can be revoked by the user or expire. Mochy then shows
  "Reconnect Apple Music" instead of failing silently.

## Branding

Use Apple Music names and badges only as Apple's Apple Music identity
guidelines allow. The module uses neutral icons plus the text "Apple Music" and
shows "Apple Music is a trademark of Apple Inc." on the account and connect
screens. Before release, check the latest guidelines and Apple's App Store
review rules for Apple Music integrations.
