# CleanMyMac Desktop Application Functional Specification

Research date: July 6, 2026  
Reference product: CleanMyMac by MacPaw, current public site version 5.5.4 as of May 14, 2026  
Scope: Publicly documented CleanMyMac desktop functionality, user flows, requirements, safety behavior, edition differences, and acceptance criteria.

## 1. Product Summary

CleanMyMac is a macOS maintenance, cleanup, protection, storage-management, and performance application. The current product is positioned as an all-in-one Mac care tool that removes system junk, scans for malware, manages app updates and uninstallations, finds duplicate or large files, visualizes storage, manages cloud-storage clutter, and monitors Mac health from a menu-bar utility.

The application is organized around these main surfaces:

- Smart Care
- Cleanup
- Protection
- Performance
- Applications
- My Clutter
- Space Lens
- Cloud Cleanup
- My Tools
- My Activity
- The Menu
- Settings and permissions

High-level functional inventory:

| Surface | Main job | Primary output |
| --- | --- | --- |
| Smart Care | Run a guided all-in-one routine | Selected cleanup, protection, maintenance, update, and duplicate-removal actions |
| Cleanup | Remove safe junk | Reclaimed local disk space |
| Protection | Detect threats and reduce privacy exposure | Removed malware, cleared traces, revoked risky permissions |
| Performance | Run maintenance and manage background load | Completed maintenance tasks and reduced startup/background burden |
| Applications | Update, uninstall, and clean app leftovers | Updated apps, fully removed apps, removed orphaned files |
| My Clutter | Review user files that may be redundant | Removed duplicates, similar images, large/old files, and downloads |
| Space Lens | Visualize local storage | Storage map and user-selected removals |
| Cloud Cleanup | Manage cloud and synced files | Removed cloud files, removed synced files, or unsynced local copies |
| My Tools | Launch individual tools quickly | Direct access to targeted workflows |
| My Activity | Track health and product impact | Health score, recommendations, progress, usage insights |
| The Menu | Monitor system status from menu bar | Alerts, metrics, and quick actions |

## 2. Platform and Distribution Requirements

### 2.1 Supported Environment

- The app must run on macOS 11 or later.
- The minimum display size must support 1200 x 800 px.
- The app package size target is approximately 320 MB.
- The app is available through the MacPaw Store, Setapp, and the Mac App Store.
- MacPaw Store and Setapp editions should expose the fullest functionality.
- The App Store edition must comply with Apple sandboxing and app-review limitations, so some features are unavailable or restricted.

### 2.2 Editions

The app must expose edition-aware feature availability. If a feature is missing because of App Store restrictions, the UI should avoid presenting it as a defect and should explain that the edition has limited system privileges.

Core edition differences:

| Area | MacPaw Store / Setapp | App Store |
| --- | --- | --- |
| Cleanup | Full system-junk groups, mail attachments, trash bins | Limited system-junk groups, mail attachments, trash bins |
| Protection | Malware, privacy, app permissions | Malware and partial privacy; no Safari privacy, Wi-Fi network cleanup, or app permissions in module view |
| Performance | Maintenance tasks, login items, background items | Login items and background items; maintenance tasks restricted |
| Applications | Uninstaller, updater, leftovers | Uninstaller and leftovers; updater restrictions |
| My Clutter | Large & old files, duplicates, similar images, downloads | Same scope |
| Space Lens | Available | Available |
| Cloud Cleanup | Available | Available |
| The Menu | Full monitor and alert set | Partial protection and alert restrictions |

## 3. Information Architecture

### 3.1 Primary Navigation

The left sidebar should contain:

1. Smart Care
2. Cleanup
3. Protection
4. Performance
5. Applications
6. My Clutter
7. Space Lens
8. Cloud Cleanup
9. My Tools
10. My Activity

The menu-bar utility should be available independently as The Menu.

### 3.2 Shared Module Interaction Pattern

Most full modules follow the same flow:

1. User opens a module from the sidebar.
2. User clicks `Scan`.
3. App scans relevant locations and computes grouped results.
4. App displays summary tiles for recommended quick actions.
5. User can run a quick action or open detailed review.
6. User selects or deselects items.
7. User executes `Clean`, `Remove`, `Uninstall`, `Revoke`, `Run`, `Unsync`, or equivalent action.
8. App shows completion state and reclaimed space, removed threats, changed permissions, or completed tasks.
9. User can click `Start Over`, confirm, and rescan.

Shared requirements:

- Results must be grouped by category and must support detail review before destructive action.
- System-critical files must be protected from deletion.
- The app must not delete user files or app data unless the user explicitly selects them or confirms the recommended action.
- Each destructive or system-changing action must provide clear final confirmation or a clearly labeled action button.
- Right-click contextual actions should be provided where relevant: reveal in Finder, get info, preview with Quick Look, add to ignore list, select, deselect.
- The app should remember ignore-list choices and exclude ignored items from future scans.

## 4. Smart Care

### 4.1 Purpose

Smart Care is the default optimization routine. It combines selected checks from the major modules into one scan but does not replace the full module workflows.

### 4.2 Included Tasks

Smart Care must launch and summarize:

- Cleanup: system junk, mail attachments, trash bins
- Protection: quick malware scan and automatic threat selection
- Performance: periodic maintenance scripts and DNS cache flushing where available
- Applications: app update recommendations, excluding system apps and macOS updates
- My Clutter: duplicate files in Downloads

### 4.3 User Flow

1. User opens CleanMyMac.
2. User clicks `Scan` on the welcome or Smart Care screen.
3. App scans the included modules.
4. App displays result tiles:
   - Reclaimable safe cleanup data
   - Found threats
   - Maintenance tasks
   - Available app updates
   - Duplicate files ready for review/removal
5. App selects all Smart Care tasks by default.
6. User may clear the checkbox on any tile to skip that task.
7. User may click `Review` inside a tile to change selections.
8. User clicks `Run`.
9. App performs selected tasks and shows final optimization summary.

### 4.4 Settings

Smart Care must be configurable in Settings > Scanning > Smart Care:

- User can disable a whole module.
- User can disable a category.
- User can disable a lower-level group.
- Deselected items appear disabled in results and can be re-enabled from the tile.

## 5. Cleanup Module

### 5.1 Purpose

Cleanup removes safe-to-delete junk and temporary data to reclaim local storage.

### 5.2 Cleanup Categories

The Cleanup module must include:

- System Junk
- Mail Attachments
- Trash Bins

System Junk groups:

- Broken login items
- Broken preferences
- Deleted users
- Document versions
- iOS device backups
- Language files
- System cache files
- System log files
- Universal binaries
- User cache files
- User log files
- Xcode junk

Trash Bin groups:

- Startup drive trash
- External drive trash
- Local Mail trash

### 5.3 User Flow

1. User opens `Cleanup`.
2. User clicks `Scan`.
3. App scans known junk locations and computes safe-to-delete candidates.
4. App presents quick cleanup tiles and total reclaimable space.
5. User can click `Clean` for recommended selections or `Review All Junk` to inspect categories.
6. In review, user can select/deselect groups and individual items where supported.
7. User clicks `Clean Up`.
8. App deletes selected items and shows reclaimed space.

### 5.4 Safety Requirements

- The app must rely on a safety database or equivalent ruleset to prevent deletion of required macOS, app, or user data.
- The app must never remove complete cache folders when only cache contents are safe.
- The app must warn or block if a target is active, protected, or system-critical.
- User files must remain untouched unless the user explicitly selects a user-file cleanup category.

## 6. Protection Module

### 6.1 Purpose

Protection detects malware, removes privacy traces, and manages app permissions.

### 6.2 Malware Finder

The malware engine must detect and remove common macOS threats. The documented malware taxonomy includes:

- Adware
- Backdoor
- Botnet
- Dropper
- Exploit
- Installer
- Keylogger
- Miner
- Potentially unwanted app
- Ransomware
- Riskware
- Rootkit
- Spyware
- Stealer
- Trojan
- Virus
- Worm
- Other malicious software

### 6.3 Malware Scan Flow

1. User opens `Protection`.
2. Optional: user clicks `Configure Scan` to choose scan mode and additional targets.
3. User clicks `Scan`.
4. App scans for malware.
5. If threats are found, app displays a threat tile.
6. User can click `Remove` to remove all automatically selected threats.
7. User can click `Review` to inspect malware name, type, affected file count, description, and files.
8. User can expand a threat to view files.
9. User may right-click a file to reveal in Finder, get file info, add to Ignore List, or preview via Quick Look.
10. User clicks `Remove`.

### 6.4 Scan Modes

The app must support:

- Quick Scan: fastest scan, common malware locations, standard rules.
- Balanced Scan: more locations and broader detection rules.
- Deep Scan: most comprehensive scan, more rules, less common threats, higher time and resource use.

### 6.5 Extra Malware Targets

The app must allow optional scanning of:

- DMG disk images
- Email attachments downloaded by email apps
- Archives such as ZIP, RAR, and PKG
- Supported non-encrypted external USB drives
- Downloaded iCloud files

Email attachment scanning requires Full Disk Access.

### 6.6 Real-Time and Background Protection

The app should include:

- Real-time monitoring for new installations and suspicious activity.
- Background scanning for malicious activity.
- Malware database updates.
- Protection functionality that continues even if The Menu is turned off.

### 6.7 Privacy Items

The app must find and remove activity traces without deleting actual user files.

Privacy groups:

- Safari
- Google Chrome
- Firefox
- Recent Items Lists
- Wi-Fi Networks

Browser-related items:

- Autofill values
- Browsing history
- Cookies
- Downloads history
- HTML5 local storage for Safari
- Saved passwords for Firefox and Chrome
- Search queries for Chrome
- Tabs from last session

Recent item lists:

- Recently accessed servers
- Recently launched apps
- Recently opened documents

Wi-Fi groups:

- Open networks
- Secure networks

On macOS Sonoma and later, Wi-Fi network removal must route users to System Settings when direct removal is not allowed.

### 6.8 Privacy Flow

1. User opens `Protection`.
2. User clicks `Scan`.
3. App displays recommended privacy item tiles.
4. User clicks `Remove` for a quick removal or `Review` for details.
5. User selects browser data, recent items, or Wi-Fi items.
6. If a browser is open and blocks full detection, app prompts user to quit it.
7. User clicks `Remove`.
8. App removes only items in the currently viewed privacy category.

### 6.9 Application Permissions

The app must review and revoke app permissions such as contacts, screen recording, camera, microphone, files, folders, photos, and other macOS privacy privileges.

Flow:

1. User opens `Protection`.
2. User clicks `Scan`.
3. App surfaces risky or recently granted permissions in tiles.
4. User clicks `Review`.
5. User selects permissions to revoke.
6. User clicks `Revoke`.
7. App revokes selected permissions or routes user to macOS settings if direct revocation is restricted.

## 7. Performance Module

### 7.1 Purpose

Performance runs maintenance tasks and helps control processes that affect startup and system responsiveness.

### 7.2 Maintenance Tasks

The module must support:

- Flush DNS Cache
- Free Up Purgeable Space
- Reindex Spotlight
- Repair Disk Permissions
- Periodic Scripts
- Speed Up Mail
- Free Up RAM
- Thin Time Machine Snapshots

Availability constraints:

- Periodic Scripts are available on macOS Ventura 13 and earlier.
- Free Up RAM is available on Intel-based Macs only.
- Thin Time Machine Snapshots is available only when Time Machine is configured.
- Maintenance tasks are not available in the App Store edition.

### 7.3 Performance Flow

1. User opens `Performance`.
2. User clicks `Scan`.
3. App scans for recommended maintenance tasks, login items, and background items.
4. App may show tiles such as Free Up RAM, Thin Time Machine Snapshots, or weekly maintenance.
5. User clicks `Run Tasks` for the recommendation or `Review` to inspect.
6. User may click `View All Tasks` and select `Maintenance Tasks`.
7. User selects tasks.
8. User clicks `Run`.
9. App runs selected tasks and shows completion state.

### 7.4 Task-Specific Requirements

- Flush DNS Cache should clear local DNS records for connection and DNS-change issues.
- Free Up Purgeable Space should delete safe purgeable files without affecting essential files, apps, or personal files.
- Reindex Spotlight should rebuild search indexes and warn that indexing can temporarily slow the Mac.
- Repair Disk Permissions should repair corrupted permissions that cause access or app issues.
- Periodic Scripts should run daily, weekly, and monthly macOS maintenance scripts where supported.
- Speed Up Mail should reindex the Mail database and recommend cleaning Junk/Trash before running.
- Free Up RAM should release unused memory where supported.
- Thin Time Machine Snapshots should shrink local Time Machine snapshots without affecting backups.

### 7.5 Login Items and Background Items

The module must allow users to:

- Review apps that open automatically at startup.
- Disable or remove login items.
- Review background apps and processes.
- Control unnecessary background activity where macOS allows it.

## 8. Applications Module

### 8.1 Purpose

Applications manages installed apps, updates, and leftovers.

### 8.2 Uninstaller

Flow:

1. User opens `Applications`.
2. User clicks `Scan`.
3. App displays apps recommended for removal, especially apps unused for over six months.
4. User clicks `Review` to inspect recommendations or `Manage My Applications` > `Uninstaller` to inspect all apps.
5. User selects apps and resources.
6. User clicks `Uninstall`.
7. App removes selected apps and associated resources.

App details:

- Name
- Last opened date
- Total size including resources
- App resource list
- Sort by size, name, or last opened date

App groups:

- All Applications
- Unused
- Suspicious
- Selected
- Stores
- Vendors
- Plugins

Context actions:

- Select/deselect app and resources
- Reveal in Finder
- Get app info
- Add to ignore list
- Preview via Quick Look

Constraints:

- System apps cannot be removed.
- App Store edition cannot remove App Store app core binaries, but can remove related files.

### 8.3 App Updater

The app must check and install latest stable app versions where supported.

Update sources:

- App Store updates
- Custom updates
- macOS updates, except excluded in some Smart Care contexts and restricted in App Store edition
- Sparkle updates

Flow:

1. User opens `Applications` or Smart Care.
2. App scans installed apps for available updates.
3. App displays available updates with app names and versions where available.
4. User selects updates.
5. User clicks `Update`.
6. App downloads and installs selected updates or opens the relevant update source if direct update is restricted.

### 8.4 App Leftovers

The app must locate and remove:

- Leftover files from deleted apps
- Installers

Flow:

1. User opens `Applications` or `My Tools > App Leftovers`.
2. App scans for orphaned app-related files.
3. User reviews grouped leftovers.
4. User removes selected leftovers.

## 9. My Clutter Module

### 9.1 Purpose

My Clutter finds user-controlled files that may be unnecessary or redundant. Unlike safe cleanup, it should avoid making strong deletion decisions for personal files unless a tool provides smart selection.

Tools:

- Large & Old Files
- Duplicates
- Similar Images
- Downloads

### 9.2 Large & Old Files

Flow:

1. User opens `My Clutter`.
2. User selects a scan location, such as the user folder or an external drive.
3. User clicks `Scan`.
4. User clicks `Review All Files`.
5. User selects `Large & Old Files`.
6. App displays files of at least 50 MB grouped by kind, size, or access date.
7. User selects files manually.
8. User clicks `Remove`.
9. App permanently deletes selected files, bypassing Trash.

Requirements:

- The app must not automatically select large or old files for deletion.
- The app must clearly warn that deletion bypasses Trash.

### 9.3 Duplicate Finder

Flow:

1. User opens `My Clutter`.
2. User selects scan location.
3. User clicks `Scan`.
4. App may show a quick tile for duplicate files from the last three months.
5. User clicks `Review` or `Review All Files > Duplicates`.
6. App groups duplicate sets.
7. User can apply smart selection, deselect group, or add group to ignore list.
8. User can inspect file name, location, creation date, size, preview, and metadata.
9. User selects duplicates.
10. User clicks `Remove`.
11. App permanently deletes selected duplicates, bypassing Trash.

### 9.4 Similar Images

Flow:

1. User opens `My Clutter`.
2. User selects scan location.
3. User clicks `Scan`.
4. App groups near-identical images or photos taken in short intervals.
5. App may show Photos app similar-image findings in a tile.
6. User clicks `Review` or `Review All Files > Similar Images`.
7. App groups similar images and marks suggested keepers with a visual indicator.
8. User may apply smart selection or manually select images.
9. User clicks `Remove`.

Deletion behavior:

- Images in Photos are moved to Recently Deleted.
- Other image files are deleted permanently, bypassing Trash.

### 9.5 Downloads

The app must review one-time-use files from supported download sources:

- Google Chrome
- Safari
- Slack

Flow:

1. User opens `My Clutter` or `My Tools > Downloads`.
2. App scans supported download locations.
3. App groups found files by source and relevance.
4. User reviews and selects files.
5. User removes selected files.

## 10. Space Lens

### 10.1 Purpose

Space Lens visualizes storage usage with folder and file bubbles sized by disk usage. It supports internal drives, external drives, and selected folders.

### 10.2 Flow

1. User opens `Space Lens`.
2. App selects the main drive by default.
3. User optionally chooses another volume or folder.
4. User clicks `Scan`.
5. App builds a storage map.
6. App displays top-level folders and files sorted largest first with bubble visualization.
7. User explores the map.
8. User selects items.
9. User clicks `Review and Remove`.
10. User confirms final selections.
11. User clicks `Remove`.
12. App deletes selected items and shows reclaimed space.

### 10.3 Results Interaction

The results screen must include:

- Largest-first list
- Bubble map
- `Other items` group for items outside the heaviest visible set
- Hover sync between list and bubbles
- Storage breakdown chart for used, free, purgeable, and selected space
- Breadcrumb navigation
- Back/forward navigation
- Double-click folder or bubble to drill down
- Double-click empty bubble area to move up one level

### 10.4 Safety

- System-required files and folders must be unselectable.
- Purgeable space should be explained and routed to Performance where appropriate.

## 11. Cloud Cleanup

### 11.1 Purpose

Cloud Cleanup manages clutter in connected cloud drives and locally synced cloud files.

Supported services:

- iCloud Drive
- Google Drive
- OneDrive
- Dropbox

### 11.2 Connection Requirements

- iCloud Drive: one iCloud Drive at a time; must already be set up locally on the Mac; web connection is not supported.
- Google Drive: desktop app, web app, or both; multiple accounts supported.
- OneDrive: desktop app, web app, or both; multiple accounts supported.
- Dropbox: web app only; multiple accounts supported.

### 11.3 Core Actions

The app must allow users to:

- Delete cloud-only files directly.
- Remove synced files from both Mac and cloud.
- Unsync files from the Mac while keeping originals in the cloud.
- Identify large cloud files.
- Identify large locally synced cloud files.
- Reduce cloud sync time by removing redundant files.

### 11.4 Scan Summary

After connection and scan, the app must show:

- All files stored in cloud
- Locally synced files
- Large cloud files
- Large locally synced files

### 11.5 All Files / Synced Files Flow

1. User opens `Cloud Cleanup`.
2. User connects or selects a cloud service.
3. User clicks `Scan`.
4. App builds a visual map similar to Space Lens.
5. User explores folders via list, bubbles, breadcrumbs, and back/forward controls.
6. User selects items.
7. If reviewing all cloud files, user clicks `Review & Remove`.
8. If reviewing locally synced files, user clicks `Review & Unsync`.
9. App removes selected cloud files or unsyncs selected local files according to context.

### 11.6 Large Files Flow

1. User opens large cloud files or large locally synced files.
2. App displays list grouped by kind, size, or access date.
3. User selects files.
4. For cloud files, user clicks `Remove`.
5. For locally synced files, user clicks `Unsync`.

## 12. My Tools

### 12.1 Purpose

My Tools provides direct shortcuts to individual tools without requiring a full parent-module scan first.

### 12.2 Available Tools

The app must include:

- App Leftovers
- App Updater
- Application Permissions
- Background Items
- Downloads
- Duplicate Finder
- Large and Old Files
- Login Items
- Mail Attachments
- Maintenance Tasks
- Malware Finder
- Privacy Items
- Similar Images
- System Junk
- Time Machine Snapshot
- Trash Bins
- Uninstaller

### 12.3 Flow

1. User opens `My Tools`.
2. User browses or searches for a tool.
3. User optionally pins frequently used tools as favorites.
4. User launches the tool.
5. App opens the targeted workflow directly.

## 13. My Activity

### 13.1 Purpose

My Activity is a dashboard for health, recommendations, cleanup/protection progress, and usage statistics.

### 13.2 Functional Requirements

The app should show:

- Mac Health status and recommendations
- Local storage cleanup progress
- Cloud cleanup progress
- Protection insights
- Usage statistics
- Time saved through automated routines
- Announcements and newsletter communications where enabled

## 14. Mac Health

### 14.1 Purpose

Mac Health provides a summarized evaluation of the Mac's condition based on performance, security, cleanliness, and hardware/system signals.

### 14.2 Health Score

The app must display one of:

- Excellent
- Good
- Fair
- Requires Attention
- Critical

### 14.3 Health Factors

The score must consider:

- Detected malware
- Critical disk health
- Critical battery health
- Low disk space
- Pending app updates
- Unused apps
- Overfilled Trash
- Long Mac uptime
- Whether Full Disk Access is granted
- Whether Smart Care or deep malware scan was run recently
- Whether The Menu is off
- Whether real-time malware monitoring is off
- Whether modules have not been run for a long time

### 14.4 Flow

1. User opens The Menu or My Activity.
2. App displays health score.
3. User opens details to view recommendations.
4. User acts on recommended cleanup, optimization, or security tasks.

## 15. The Menu

### 15.1 Purpose

The Menu is a menu-bar monitoring and quick-action surface. It provides status and alerts without requiring the full app window.

### 15.2 Monitors

The Menu must include:

- Mac Health
- Protection status
- Storage
- RAM
- Battery
- CPU
- Network
- Connected devices

### 15.3 Storage Monitor

The Menu should show:

- Available disk space
- Storage breakdown
- Disk temperature
- Disk health
- Low-space alerts
- Empty Trash recommendation

### 15.4 RAM Monitor

The Menu should show:

- Available RAM
- Memory pressure
- Memory allocation among macOS, apps, and available memory
- Swap file size
- Memory-intensive apps
- Free Up Memory action where available

### 15.5 Battery Monitor

The Menu should show:

- Battery health
- Battery temperature
- Battery-drain alerts

### 15.6 CPU Monitor

The Menu should show:

- CPU usage
- CPU load chart
- Mac uptime
- CPU temperature
- CPU-intensive apps

### 15.7 Network Monitor

The Menu should show:

- Network connection security
- Unsafe connection warnings where detectable

### 15.8 Connected Devices Monitor

The Menu should show connected devices such as:

- iPhones
- iPads
- Headphones
- External devices

It should also alert for low Bluetooth device battery where supported.

### 15.9 Alerts and Recommendations

The Menu should support alerts for:

- Battery drain
- Empty Trash
- Heavy RAM usage
- Hung apps
- Low Bluetooth device battery
- Low external drive space
- Low free space
- Malware detection
- Incorrect app uninstall behavior
- Available app updates
- Payment detail issues

### 15.10 Menu Controls

The app must allow users to:

- Turn The Menu on or off.
- Turn today's recommendations on or off.
- Toggle real-time malware monitoring.
- Toggle background scanning.

## 16. Settings, Permissions, and Background Services

### 16.1 Full Disk Access

The app should request Full Disk Access when needed for deeper cleanup, email attachment scanning, and protected locations. It must explain why the permission is needed and why granting it is safe.

### 16.2 Background Items

The app uses background components for monitoring, malware protection, and updates. Settings and onboarding must explain these components:

- Health Monitor: collects system information, tracks system activity, displays health indicators, supports malware protection.
- CleanMyMac Agent: performs background and privileged operations where required.
- CleanMyMac Updater: checks, downloads, and installs CleanMyMac updates.

### 16.3 Language

The app should support language switching for documented supported locales.

### 16.4 Ignore List

The app must allow safe items to be ignored from future scans in malware, duplicate, app, and file workflows where documented.

## 17. Safety, Privacy, and Trust Requirements

- The app must be Apple-notarized for MacPaw Store distribution.
- The app must use conservative deletion rules for system files.
- User files must not be deleted without explicit user choice.
- Destructive file workflows must distinguish Trash-based deletion from permanent deletion.
- Malware handling must support review before removal.
- Privacy cleanup must state that downloaded files themselves are not removed when only download history is cleaned.
- Browser cleanup must explain that open browsers may need to be quit.
- Cloud Cleanup must distinguish deleting from cloud, deleting from both Mac and cloud, and unsyncing local copies.
- App permissions revocation must respect macOS permission boundaries and route to System Settings when necessary.

## 18. Acceptance Criteria

### 18.1 Smart Care

- Given the user runs Smart Care, when the scan completes, then the app displays tiles for cleanup, protection, performance, applications, and clutter where findings exist.
- Given a user deselects a Smart Care tile, when they click Run, then the app skips that tile's tasks.
- Given a user disables a Smart Care module in settings, when they scan, then that module is shown as disabled or omitted according to product behavior.

### 18.2 Cleanup

- Given system junk is found, when the user clicks Clean, then only preselected safe files are removed.
- Given the user opens review, when they deselect a category, then those files are not deleted.
- Given a system-critical file is encountered, then it is not selectable for deletion.

### 18.3 Protection

- Given malware is found, when the user opens Review, then each threat shows name, type, affected file count, and associated files.
- Given a user adds a malware file to Ignore List, then future scans do not prompt removal for that item unless ignored items are reset.
- Given Chrome is open during privacy scan, then the app prompts the user to quit Chrome if required for full detection.
- Given the user revokes a permission, then the selected app no longer has that permission or the user is routed to macOS settings.

### 18.4 Performance

- Given Time Machine is not configured, then Thin Time Machine Snapshots is unavailable.
- Given an Apple silicon Mac, then Free Up RAM is unavailable if the feature is Intel-only.
- Given the user runs Reindex Spotlight, then the app warns or communicates that search performance may be temporarily affected.

### 18.5 Applications

- Given an app has not been opened in over six months, then it appears in the unused app recommendations.
- Given the user uninstalls an app, then associated resources are shown and removed when selected.
- Given the selected app is a system app, then it cannot be removed.

### 18.6 My Clutter

- Given large files are found, then none are automatically selected for deletion.
- Given duplicate groups are found, when the user applies smart selection, then redundant copies are selected while at least one copy remains unselected.
- Given Photos library similar images are removed, then they move to Photos Recently Deleted.
- Given non-Photos similar images are removed, then they are deleted permanently.

### 18.7 Space Lens

- Given a scan completes, then folders and files are displayed as a largest-first list and size-proportional bubbles.
- Given a user selects files and clicks Review and Remove, then a final list appears before deletion.
- Given a system-required item appears, then it cannot be selected.

### 18.8 Cloud Cleanup

- Given the user reviews all cloud files and selects items, when they click Review & Remove, then selected items are removed from cloud storage.
- Given the user reviews locally synced files and selects items, when they click Review & Unsync, then local copies are removed while cloud originals remain.
- Given the user connects Dropbox, then connection is through web app only.

### 18.9 The Menu

- Given The Menu is enabled, then it shows Mac Health and monitor cards.
- Given real-time monitoring is off, then Mac Health reflects reduced protection.
- Given low disk space is detected, then a storage alert or recommendation appears.

## 19. Open Questions for Product Build

These items need product-owner decisions if this spec is used to build a similar product:

- Exact malware database update cadence.
- Exact scan paths and exclusion rules for each cleanup group.
- Whether permanent deletion should require a second confirmation in My Clutter and Space Lens.
- Exact threshold for "large" files beyond the documented 50 MB for Large & Old Files.
- Whether App Updater should update apps silently or require per-app confirmation.
- Whether health score should be rule-based, weighted, or model-assisted.
- Required telemetry, opt-in, and privacy policy controls.
- Whether to provide rollback for removed items where technically possible.

## 20. Source Links

- CleanMyMac product page: https://macpaw.com/cleanmymac
- CleanMyMac Knowledge Base index: https://macpaw.com/support/cleanmymac/knowledgebase
- Smart Care: https://macpaw.com/support/cleanmymac/knowledgebase/smart-care
- Mac Health: https://macpaw.com/support/cleanmymac/knowledgebase/mac-health
- My Tools: https://macpaw.com/support/cleanmymac/knowledgebase/my-tools
- Feature availability and differences: https://macpaw.com/support/cleanmymac/knowledgebase/missing-features
- Find and remove malware: https://macpaw.com/support/cleanmymac/knowledgebase/malware-removal
- Moonlock Engine: https://macpaw.com/support/cleanmymac/knowledgebase/moonlock-engine
- Protection scan modes: https://macpaw.com/support/cleanmymac/knowledgebase/protection-scan-modes
- Extra malware scan options: https://macpaw.com/support/cleanmymac/knowledgebase/protection-scan-options
- Privacy cleanup: https://macpaw.com/support/cleanmymac/knowledgebase/privacy
- App permissions: https://macpaw.com/support/cleanmymac/knowledgebase/app-permissions
- Maintenance tasks: https://macpaw.com/support/cleanmymac/knowledgebase/maintenance-tasks
- Uninstaller: https://macpaw.com/support/cleanmymac/knowledgebase/uninstaller
- Large and old files: https://macpaw.com/support/cleanmymac/knowledgebase/large-and-old
- Duplicate files: https://macpaw.com/support/cleanmymac/knowledgebase/duplicate-files
- Similar images: https://macpaw.com/support/cleanmymac/knowledgebase/similar-images
- Space Lens start: https://macpaw.com/support/cleanmymac/knowledgebase/space-lens
- Space Lens results: https://macpaw.com/support/cleanmymac/knowledgebase/space-lens-results
- Space Lens removal: https://macpaw.com/support/cleanmymac/knowledgebase/space-lens-cleanup
- Cloud Cleanup overview: https://macpaw.com/support/cleanmymac/knowledgebase/cloud-cleanup
- Cloud Cleanup start: https://macpaw.com/support/cleanmymac/knowledgebase/cloud-cleanup-start
- Cloud Cleanup scan results: https://macpaw.com/support/cleanmymac/knowledgebase/cloud-cleanup-scan-summary
- The Menu index: https://macpaw.com/support/cleanmymac/knowledgebase/the-menu
- What is new / release history: https://macpaw.com/cleanmymac/whats-new
- MacPaw cache cleanup guide with Cleanup module flow: https://macpaw.com/how-to/clear-cache-on-mac
