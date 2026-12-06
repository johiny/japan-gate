# Japan Gate - configuration (optional).
#
# This file is the only layer that overrides the defaults in vpngate-lib.ps1.
# Delete it and the project keeps working with the built-in values.
# The JAPANGATE_PROFILE / JAPANGATE_COUNTRY / JAPANGATE_STATE_DIR /
# JAPANGATE_API_URL environment variables take precedence over this file.
@{
    # Name of the VPN profile in Windows (Settings > Network > VPN).
    ProfileName = 'VPN Gate JP'

    # Exit country, two-letter ISO code: JP, KR, TW, TH, SG, US, DE...
    CountryCode = 'JP'

    # How many relays to try per session before giving up.
    MaxCandidates = 3

    # Discard relays with more active sessions than this.
    MaxSessions = 200

    # Refresh interval for the relay list, in minutes.
    CacheMinutes = 10

    # Watchdog tempo: polls every PollSeconds and checks the tunnel every
    # PollSeconds * ReconnectEveryTicks seconds.
    PollSeconds = 2
    ReconnectEveryTicks = 10
    MaxReconnectAttempts = 5

    # Names of the shortcuts created by install.ps1.
    ShortcutSessionName = 'VPN Gate Japan (window)'
    ShortcutOffName = 'VPN Gate Japan - Turn off'

    # State folder (relay cache, guardian.log, guardian.pid).
    # Empty = next to the scripts; if that folder is not writable it uses
    # %LOCALAPPDATA%\JapanGate.
    StateDir = ''
}
