# NXFlux


> Репозиторий: https://github.com/nxrtwee/nxflux
Objective-C приложение для iOS **26.x – 27.x**: установка обоев PosterBoard
(`.tendies` / `.tendiex`) и тем клавиатуры пароля (`.passthm`) без
джейлбрейка — на уровне `containermanagerd`.

Не форк и не «Nugget-образное» приложение: запись в чужие контейнеры идёт
через контейнерный escape из [kamui-escape](https://github.com/murk-sus/kamui-escape)
(MIT) — symlink на part-каталоге app-group контейнера заставляет
`containermanagerd` выдать sandbox-extension на целевой путь. Ядро
вендорится как есть (`src/core/BQCore.*`), логика `.passthm`-матрицы
портирована из [AirCard](https://github.com/madellahellbent2113/AirCard) (MIT).

## Возможности

- **Обои**: импорт `.tendies` / `.tendiex` / `.zip`, запись дескрипторов в
  PosterBoard-провайдеры (Collections / Mercury / Photos), Reset, открытие
  PosterBoard, респринг. Роллбэк при неудаче — из kamui.
- **Пароль**: применение `.passthm` (PNG `{lang}-{digit}-{subtext}--white[-bold].png`)
  в `/var/mobile/Library/Caches/TelephonyUI-8/9/10` для всех локалей
  (включая кириллические подписки), автоматический бэкап и Revert на сток.
- **`.tendiex`**: WinZip AES-256 расшифровка (`src/core/TXZip.m`).
  Пароль задаётся в Settings → `.tendiex password` (см. Known issues).
- **Диагностика**: доступность PosterBoard/TelephonyUI, app group, лог.

## Требования на устройстве

Главной (class-7) стратегии нужен entitlement **`com.apple.security.application-groups`**
— подойдёт любой group. Варианты установки:

- **LiveContainer** (проще всего) — гостевое приложение наследует app group
  хоста, ничего дополнительно делать не нужно;
- **SideStore / AltStore** — включить app groups в параметрах подписки;
- установка «как есть» — только class-13/12 fallback'и, на 27.2 они закрыты.

## Сборка

```bash
./build.sh           # macOS: SDK от xcrun; Linux: Theos SDK
# -> build/NXFlux-0.1.0.ipa  (unsigned)
```

CI: GitHub Actions собирает unsigned IPA на macos-15 (`.github/workflows/build.yml`),
артефакт — вкладка Actions, релизы по тегам. Подпись — на устройстве/на ПК
через LiveContainer, SideStore, Sideloadly и т.п.

## Форматы

| Формат | Что внутри | Статус |
|---|---|---|
| `.tendies` | ZIP (store/deflate) с PosterBoard дескрипторами | работает |
| `.tendiex` | то же + WinZip AES-256 (random salt, PBKDF2-HMAC-SHA1 ×1000) | пароль не публичный — см. Known issues |
| `.passthm` | ZIP с PNG кейкапами | работает |

## Known issues

- **Пароль `.tendiex` неизвестен.** Файлы с [191.bz](https://191.bz)
  зашифрованы AES-256 (случайная соль на файл); официальные импортёры
  (Golden Nugget / 全能动态壁纸 / Pocket Poster) расшифровывают их сами,
  но на релизном iOS 27 ни один из них не работает. Псевдо-совместимость
  в приложении:
  - **Settings → .tendiex password** — задать пароль вручную;
  - **Recover .tendiex password** — офлайн-подбор по встроенному словарю
    (~10 тыс. кандидатов: тема 191.bz/tendiex, имена/UUID из самого архива,
    4-значные числа и популярные коды; занимает секунды);
  - **Convert to .tendies** — после расшифровки: пересборка в открытый
    архив без мусора (`__MACOSX`/`.DS_Store`), который читают kamui,
    Nugget и любой PosterBoard-тул на любой iOS.
- Запись в `/var/mobile/Library/Caches/TelephonyUI-*` через примитив kamui
  ожидаемо работает (daemon не валидирует путь, куда резолвится symlink),
  но требует проверки на устройстве — вкладка Settings → Run diagnostics
  покажет доступные `TelephonyUI-*`.
- Примитив не даёт root и работает только с MCM-контейнерами/путями,
  достижимыми через query; произвольные пути вне контейнеров защищены.

## Безопасность

MobileGestalt-правки (не входят в этот форк UI) могут заблокировать
устройство; PosterBoard Reset удаляет все дескрипторы, включая стоковые
(обычно восстанавливаются системой). Перед применением тем пароля делается
автобэкап в Documents → PasscodeBackup. Используйте только на своих
устройствах.

## Структура

```
src/
├── core/BQCore.h/.m    — вендоренный kamui-escape (escape, PosterBoard, zip, respring)
├── core/TXZip.h/.m     — WinZip AES-256 расшифровка (.tendiex)
├── core/TXPassthm.h/.m — .passthm: парсинг, матрица имён, установка/Revert
├── ui/…                — Wallpapers / Passcode / Settings
├── TXUI, AppDelegate, SceneDelegate, RootTabBarController, main.m
└── Info.plist, *.lproj, respring.html
build.sh                — clang → Payload → unsigned IPA
.github/workflows/      — CI
```

## Credits

- kamui-escape — escape-примитив и ядро PosterBoard-пайплайна (MIT)
- AirCard — логика universal-флешера `.passthm` (MIT)
- bad_query research — forcequitOS, 0xjohnny
- NeoSpring respring — neonmodder123, skadz108
- Формат `.passthm` — экосистема Cowabunga

## License

MIT — см. [LICENSE](LICENSE), сторонние компоненты — [THIRD_PARTY.md](THIRD_PARTY.md).
