# CxyzzAdmin 1.0.0

CxyzzAdmin is a standalone administration menu for FiveM, developed by CxyzzLabs.

Designed to work with ESX, QBCore, Qbox and other frameworks without requiring a SQL database.

## Features

- Player management and moderation tools
- Temporary and permanent bans
- Cached Players and Punishment History
- In-game report system
- Staff Duty and NoClip
- Staff Immunity
- Vehicle, ped and prop cleanup
- Discord webhook logging
- Customizable menu appearance
- Fully configurable ACE permissions

## Installation

1. Place the `CxyzzAdmin` folder inside your server resources folder.
2. Open `config.lua` and configure the script to your preference.
3. Configure your staff ranks and permissions in `permissions.cfg`.
4. Add the following lines to your `server.cfg`:

```cfg
exec @CxyzzAdmin/permissions.cfg
ensure CxyzzAdmin
```

5. Assign yourself to the appropriate staff group.
6. Restart your server and press F10 to open the admin menu.

## Keybinds

| Keybind | Description |
| --- | --- |
| F10 | Open the admin menu |
| F2 | Toggle NoClip |
| Q | Stop spectating |

Registered keybinds can be changed through the FiveM settings.

## Commands

| Command | Description |
| --- | --- |
| /cxyzzadmin | Open the admin menu |
| /calladmin | Submit a report |
| /staffduty | Toggle staff duty when enabled |
| /carclear | Schedule vehicle cleanup |
| /pedclear | Schedule ped cleanup |
| /serverclear | Schedule server entity cleanup |
| /cxyzzadmin_unban | Unban a player using their ban ID |

All staff commands require the appropriate ACE permissions.

## Configuration

- `config.lua` - General script settings.
- `permissions.cfg` - Staff ranks and ACE permissions.
- `server.cfg` - Staff assignments and resource startup.

The included staff ranks are examples and can be customized to fit your server. You can create your own groups and choose which permissions each rank should have.

Keep test mode disabled if present and store private Discord webhooks server-side.

## License

Copyright 2026 CxyzzLabs. All rights reserved.

Please read [LICENSE.txt](LICENSE.txt) before using or modifying the script.
