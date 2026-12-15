CxyzzAdmin

CxyzzAdmin is a standalone administration menu for FiveM, developed by CxyzzLabs.

CxyzzAdmin is designed to work with ESX, QBCore, Qbox and other frameworks.

Installation

1. Place the CxyzzAdmin folder inside your server resources folder.
2. Open config.lua and configure the script to your preference.
3. Add the following lines to your server.cfg:

exec @CxyzzAdmin/permissions.cfg
ensure CxyzzAdmin

4. Restart your server and press F10 to open the admin menu.

Commands and Keybinds

F10 - Open the admin menu
F2 - Toggle NoClip
Q - Stop spectating

/cxyzzadmin - Open the admin menu
/calladmin - Submit a report with a reason
/staffduty - Toggle staff duty when enabled
/carclear - Schedule vehicle cleanup
/pedclear - Schedule ped cleanup
/serverclear - Schedule server entity cleanup
/cxyzzadmin_unban - Unban a player using their ban ID

All staff commands require the appropriate ACE permissions. Registered keybinds can be changed through the FiveM settings.

Configuration

General settings can be changed in config.lua. permissions can be managed in permissions.cfg. or server.cfg

Keep test mode disabled if present and store private Discord webhooks server-side.

License

Copyright 2026 CxyzzLabs. All rights reserved.

Please read LICENSE.txt before using or modifying the script.
