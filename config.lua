Config = {}

Config.OpenCommand = "cxyzzadmin"
Config.ReportCommand = "report"
Config.DutyCommand = "staffduty"
Config.OpenKey = "F10"
Config.PermissionPrefix = "cxyzzadmin"
Config.Department = "Staff"
Config.RequireDuty = false
Config.UnrestrictedTestMode = false
Config.ShowStaffIdentifiers = true
Config.MaxReportLength = 300
Config.ReportCooldownSeconds = 2
Config.MaxActiveReports = 50
Config.DefaultBanMinutes = 60
Config.MaxBanReasonLength = 240
Config.EnableDiscordLogs = true

--------------------------------------------------
-- DISCORD WEBHOOKS --
--------------------------------------------------

Config.Webhooks = {

    General = "",
    Duty = "",

    Punishments = {
        Warn = "",
        Kick = "",
        TempBan = "",
        PermBan = "",
        Unban = "",
        Freeze = "",
        Mute = ""
    },

    Reports = {
        Claimed = "",
        Closed = ""
    },

    Staff = {
        Teleport = "",
        Cleanup = ""
    }
}

--------------------------------------------------
-- EMBED COLORS --
--------------------------------------------------

Config.DiscordColors = {

    Success = 5763719,
    Warning = 16753920,
    Error = 15158332,

    Duty = 5763719,
    Kick = 15158332,
    Ban = 10038562,
    Warn = 16753920,
    Freeze = 3447003,
    Mute = 10181046,
    Teleport = 5793266,
    Report = 9807270
}