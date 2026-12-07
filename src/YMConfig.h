// Параметры подключения, перенесённые из YaMus1c: main.py + библиотека yandex_music.
#define YM_BASE_URL        @"https://api.music.yandex.net"
#define YM_USER_AGENT      @"Yandex-Music-API"                  // yandex_music USER_AGENT
#define YM_CLIENT_HEADER   @"YandexMusicAndroid/24023621"       // HEADERS['X-Yandex-Music-Client']
#define YM_LANGUAGE        @"ru"                                // Accept-Language
#define YM_TIMEOUT         5.0                                  // DEFAULT_TIMEOUT
#define YM_SIGN_SALT       @"XGRlBW9FXlekgbPrRHuSiA"            // download_info.py
#define YM_PLAIN_UA        @"python-requests/2.32.3"            // запросы requests без своих заголовков
#define YM_OAUTH_CLIENT_ID     @"23cabbbdc6cd418abb4b39c32c41195d"
#define YM_OAUTH_CLIENT_SECRET @"53bc75238f0c4d08a118e51fe9203300"
#define YM_DEVICE_CODE_URL @"https://oauth.yandex.ru/device/code"
#define YM_TOKEN_URL       @"https://oauth.yandex.ru/token"
#define YM_LOGIN_INFO_URL  @"https://login.yandex.ru/info?format=json"
#define YM_WAVE_STATION    @"user:onyourwave"
#define YM_WAVE_FROM       @"mobile-home-rup_main-user-onyourwave-default"
#define YM_DIRECT_TTL      600.0

#define YM_VERSION @"0.6.2 Public Beta"
