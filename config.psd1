# Japan Gate - configuracion (opcional).
#
# Este archivo es la unica capa que pisa los valores por defecto de
# vpngate-lib.ps1. Si lo borras, el proyecto sigue funcionando igual.
# Las variables de entorno JAPANGATE_PROFILE / JAPANGATE_COUNTRY /
# JAPANGATE_STATE_DIR / JAPANGATE_API_URL mandan por encima de este archivo.
@{
    # Nombre del perfil VPN en Windows (Configuracion > Red > VPN).
    ProfileName = 'VPN Gate JP'

    # Pais de salida, codigo ISO de 2 letras: JP, KR, TW, TH, SG, US, DE...
    CountryCode = 'JP'

    # Cuantos nodos prueba por sesion antes de rendirse.
    MaxCandidates = 3

    # Descarta nodos con mas sesiones activas que esto.
    MaxSessions = 200

    # Refresco de la lista de servidores, en minutos.
    CacheMinutes = 10

    # Ritmo del vigilante: sondea cada PollSeconds y revisa el tunel cada
    # PollSeconds * ReconnectEveryTicks segundos.
    PollSeconds = 2
    ReconnectEveryTicks = 10
    MaxReconnectAttempts = 5

    # Nombre de los accesos directos que crea install.ps1.
    ShortcutSessionName = 'VPN Gate Japon (ventana)'
    ShortcutOffName = 'VPN Gate Japon - Apagar'

    # Carpeta de estado (cache de servidores, guardian.log, guardian.pid).
    # Vacio = junto a los scripts; si esa carpeta no es escribible, usa
    # %LOCALAPPDATA%\JapanGate.
    StateDir = ''
}
