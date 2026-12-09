# Changelog

All notable changes to Showready. One section per release, newest first.
Versions follow semantic versioning: patch for fixes, minor for features.

## [0.9.4] — 2026-12-09

### Added
- "Select All" button above Save, so saving the whole list is one click.

### Fixed
- With one photo highlighted, Save saved every photo. It now saves just the highlighted ones.
- Project covers and photo thumbnails took a while to appear on launch. They are now kept on disk and show at once.

## [0.9.3] — 2026-12-08

### Fixed
- Adding photos always jumped to the very first photo ever imported. It now shows a photo you just added.

## [0.9.2] — 2026-12-08

### Added
- After a few edits, a one-time optional sign-up for update emails. Only the email and app version are sent; "No Thanks" means it never asks again.

### Fixed
- The Change bar on the photo was hard to read over light photos. It's now a solid dark bar with white text.
- Adding photos to a new project said "already imported" when they were in another project. The same photos can now go in any number of projects; only duplicates within one project are skipped.

## [0.9.1] — 2026-12-08

### Added
- Drag photos up and down to set their order ("My order" in the sort menu). Saving keeps that order and names files "01 - Kitchen.jpg", "02 - Living Room.jpg" and so on.
- Title and description for every photo, above the photo. Every Enhance with AI fills them in, never replacing what you typed. They go into the saved file names and edit-log.csv.
- The photo list shows the selected AI version as the thumbnail, and a small stack badge with the count on photos that have more than one version to choose from.
- Removed the "structurally different" warning and the ⚠ on version thumbnails; compare with the Original tab instead.
- Change box on the photo: type a change (e.g. "add a sofa facing the TV") and it is made on the version on screen, leaving the rest as is. The result is a new version.
- Enhancing many photos at once keeps rooms together: each room's first photo is staged first, then its other angles copy it, while all other photos run as usual.
- Clicking any photo of a room selects the whole room; an eye marks the angle on screen, and clicking another angle shows it.
- Same-room photos now act as one: they share one set of edits, sit together in the list with a blue bar, and Enhance Room with AI stages the first and matches the rest. Separate Photos unlinks them.
- The Tell the AI box grows as you type instead of scrolling inside one line.
- Stage as same room: select 2 or more photos of one room and group them. Stage the first; Match staging then gives the other angles the same furniture in the same places.
- Settings: the tab is now "AI Quality" with bigger Low / Medium / High cards. Versions per photo is gone: each Enhance makes one version, and enhancing again adds another.
- Settings → API Key is one simple section: paste a key (it saves itself), Get API Key, Add Credit, Clear Key, and optional step-by-step instructions.
- Titles and descriptions are always written on Enhance with AI (titles you typed are kept); the setting is gone.
- Simpler Settings: removed Photos at once, local horizon leveling, the batch-cost confirmation and the export size picker. Photos save at 2048 px. The "-virtually-enhanced" option moved next to Save.
- Setup screen: the two steps are separate cards, and Done (or Skip for Now) is centered at the bottom.
- Setup: the API key saves (and is checked) on its own a second after you paste it. No Paste or Save buttons; step 1 says "Get API Key".
- A "Name files in order" checkbox right above Save: on numbers files 01, 02… by title; off keeps the original file names.
- Settings: quality is now three clickable cards (Low, Medium, High) with what each is for and the price per photo.
- The before/after divider stays where you left it when you switch photos, instead of jumping back to the middle.
- A big blue "Save N Photos" button at the bottom of the photo list, shown once a version is picked. The toolbar is down to "Add Photos".
- "Change only this area" in Mark objects: paint what should change (like the carpet), write what you want in Tell the AI, and only that area changes. The rest of the photo stays exactly as taken.
- Quality is now just Low, Medium or High (Settings → Quality & Output), with the cost of each. Low is the default. The app picks the AI model itself and switches automatically if OpenAI retires one.
- AI edits that tint a whole room warmer are corrected back to the original's colors.
- Quick Enhance is easier to find: "Quick Enhance" and "Enhance with AI" are now two big side-by-side buttons in the edit panel, a toolbar button, and a note on the setup screen that it's free and needs no API key.
- A before-and-after welcome image on the setup screen and the empty projects screen.
- Simple OpenAI setup in two steps: get an API key (paste it in) and add credit. Offered on first launch. The app is free; no subscription.
- Add Credit buttons (home screen, edit panel, Settings) open your OpenAI billing page. Running out of credit now says so plainly, with an Add Credit button.
- Remove Key in Settings → API Key.
- "Tell the AI" box at the top of the edit panel for anything the switches don't cover, like "make the carpet look lighter". It can change how surfaces look, never the house itself. Photos edited this way are flagged in edit-log.csv.

### Fixed
- Save now follows the highlight: with several photos highlighted it saves only those ("Save 3 Highlighted Photos"); otherwise it saves every photo with a version picked ("Save All 24 Ready Photos"). The footer says "ready to save" instead of "selected".
- Virtual staging looks less fake: fewer pieces, ordinary furniture with real texture, light and grain matched to the photo, and no signs or word art.
- Dragging photos into an open project or onto the Projects screen did nothing. Drop anywhere in a project to add photos. On the Projects screen, Drop a folder to start a project named after it, or drop onto a project to add to it. A highlight shows where photos will go, and a message explains when nothing new was added.
- "Apply to all interiors/exteriors" changed photos in every project; it now changes only the project you're in, and the button hides once every photo matches.
- AI edits could shift floor and wall colors (gray vinyl turning warm brown). Only a surface you name in "Tell the AI" changes color now, color correction keeps finishes their real color, and "Turn lights on" no longer tints the whole room warm.
- Project cards on the home screen no longer run into each other when a cover photo is wide; every card is the same size.
- Closing the window and then clicking the Dock icon left the app with no window. The window now comes back.

## [0.9.0] — 2026-12-08

### Added
- A Projects home screen the app opens to. Click a project to go in; "‹ Projects" goes back. Right-click a project to delete it.
- Pick the version to save from thumbnails above the photo. Click it again to unselect. A photo's first version is selected for you; re-editing never changes your pick.
- New versions get a NEW badge until you've looked at them, and each photo shows when you last clicked Edit.
- Sort the photo list by name or by recently edited, so a batch you just re-edited stays together.
- Photos with no version selected are faded in the list, so it's clear they won't be saved.
- Tell staging what you want ("a workout room with a treadmill"). The box appears when staging is on.
- Staging for exterior photos: adds outdoor furniture like a BBQ or a table and chairs, without building anything.

### Fixed
- "Fire in fireplace" could put flames in an oven when the room had no fireplace. Fire now goes only in a real fireplace, and edits for things not in the photo (a TV, a fireplace) are skipped.
- Saving now saves only the listing you're viewing, not every listing's selected photos. Photos from several listings (in All photos) still get one subfolder each, and the save dialog says so.
- After saving, Finder opens the folder you chose instead of the folder above it.
- Saving never overwrites a photo already in the folder; a second save gets "(2)" names. The Export button is gone: Save Selected saves only the versions you picked.
- The staging and extra instructions boxes now have their title on top and a normal box to type in.

## [0.8.0] — 2026-12-07

### Added
- "Remove stray small objects" option: takes out a loose cable or a lone small table or stool. Off by default; nothing attached to the house is touched.

### Fixed
- "The model 'gpt-image-1.5' does not exist" error. OpenAI retired GPT Image 1.5 and 1 Mini; they are removed, and anyone still set to one is moved to GPT Image 2.

### Improved
- Stronger structure lock: every AI edit now starts with a rule that walls, windows, doors, stairs, the roofline and everything built into the house stay exactly as photographed. Extra instructions can't override it.

## [0.7.1] — 2026-11-06

### Improved
- The Save Selected button now uses the standard save icon.

## [0.7.0] — 2026-11-06

### Added
- A new, colorful app icon and logo. The logo fills the middle of the window when no photo is selected.

### Improved
- Saving now clearly asks which folder to save into, and opens in the folder you used last time.

## [0.6.1] — 2026-11-05

### Fixed
- Virtual staging could redraw the room (moved walls, blocked doors). Staging is now strictly add-only: the prompt locks down the room and requires every door and walkway to stay clear, and staged results get the structure check again so a redrawn room is flagged for review.

## [0.6.0] — 2026-11-05

### Added
- Delete a single edited version (trash button in the compare view), or remove photos from the library entirely (Delete key or right-click). Originals on disk are never touched.

## [0.5.0] — 2026-11-05

### Added
- Virtual staging: furnish an empty or sparse room in one of four styles. Staged photos are flagged for MLS disclosure.

### Improved
- AI model and quality moved out of the per-photo panel into Settings — they apply to every photo. The cost section still shows which model will run.

## [0.4.0] — 2026-11-05

### Added
- Scriptable import: a staged folder (and listing) can be imported unattended at launch.

### Improved
- The app is now called Rocco Show Ready.

## [0.3.0] — 2026-11-05

### Added
- Up and down arrow keys move through the photo list.

### Improved
- A photo's first (or only) version is selected for export automatically; once more versions exist, the choice is yours again.
- "Approve" is now "Select": a clearly pressable blue button that turns green once a version is chosen.

## [0.2.0] — 2026-11-05

### Added
- The photo library now survives quitting: photos, listings, edit versions and approvals are saved and restored at the next launch. Previously every quit silently emptied the app.

## [0.1.0] — 2026-11-05

First versioned release.

### Added
- Import owner-shot photos, auto-detect interior/exterior, and enhance them locally for free or with OpenAI image models.
- Optional AI edits: sky replacement, twilight, lights on, fire in fireplace, lawn repair — relight-only, with permanent structure locked down.
- A structure check scores every AI result against the original and flags redraws for review.
- Estimated cost before each edit and actual cost after, with a spend ledger and user-editable model prices.
- Saved default edit presets per photo kind, listings to group photos, and an approval flow with one-click export of approved photos.
- An edit-log.csv recording every edit for MLS disclosure.
- Automatic update checks against GitHub releases, with verified one-click install.
