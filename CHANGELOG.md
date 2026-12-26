# Changelog

Changes you can notice as a user. Version numbers match `version=` in `app/build.zsh`; new lines go under "Unreleased", and the section of a version becomes its GitHub release notes.

## 1.7

- The panel now starts with a plain answer: your Mac is fine, or what is wrong and what you can do about it.
- New, simpler look in light and dark; follow the system or choose one in Settings.
- Choose what the menu bar and the panel show. Either menu bar item can be hidden.
- Technical values moved under Details, each with a short explanation.
- A short welcome screen for new installs. Your existing settings and history are kept.
- History now also counts time when the processor was busy or memory ran short, not only heat.
- Switch between the System and Network panels with one click.
- Network panel: traffic this month and in total.
- New menu bar design: a pulse line that fills as your Mac works, with a short beat now and then. Numbers are optional.
- The network menu bar item is smaller and shows whichever is higher, download or upload. It can also show both.
- The list of busiest apps can be turned off.
- Mac App Store version: may ask for a rating with the system dialog, only in a calm moment after you open the panel yourself.
- Fixed: network totals could miss a moment each time 4 GB had passed.
- Fixed: the list of busiest apps could occasionally miss a reading while other apps were starting.

## 1.6 - 2026-11-26

First public release, on the Mac App Store and as source code.

- System panel: live CPU graph split into apps and system, memory, GPU, thermal state, memory pressure, swap, free disk and the busiest apps.
- Network panel: download and upload graph, average and peak speed, traffic today and over the last 7 days.
- Optional history of per-minute summaries, kept on your Mac for 14 days.
- Two compact menu bar items.
- Settings for what the menu bar shows, the refresh interval and opening at login.
- Turkish and English interface, App Sandbox, no data collection.
