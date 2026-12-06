# 🎂 Tort

**Помощник для поздравлений друзей ВКонтакте на macOS.**

Tort проверяет доступные даты рождения через официальный VK API, готовит поздравления и открывает диалог в браузере. Пользователь сам проверяет получателя, вставляет текст и отправляет сообщение. Автоматической отправки нет.

## Интерфейс

<p align="center">
  <img src="tort-light.png" width="49%" alt="Светлая тема Tort">
  <img src="tort-dark.png" width="49%" alt="Тёмная тема Tort">
</p>

Светлая и тёмная темы. Иллюстрации на основе реальных скриншотов приложения.

## Возможности

- Поиск сегодняшних именинников по доступным датам рождения, с постраничной загрузкой списка друзей.
- 50 нейтральных поздравлений с подстановкой имени и возможностью редактирования.
- Копирование текста и открытие HTTPS-ссылки на диалог VK.
- Локальные ручные отметки за день, сохраняющиеся после перезапуска.
- Светлая, тёмная и системная темы.
- Опциональное сохранение собственного сервисного ключа в macOS Keychain; проверка при запуске по выбору пользователя.
- Без фонового агента, внешнего ИИ и сторонних библиотек.

## Установка

Проверено на Intel Mac, macOS Monterey 12.7.6, Xcode 14.2. Сборочный скрипт предназначен для Intel (x86_64), macOS 12+. Apple Silicon и другие версии системы не проверены.

1. Скачайте исходники (Code → Download ZIP на GitHub) и распакуйте их.
2. Установите Xcode или совместимые инструменты разработки, если они ещё не установлены.
3. Запустите `Собрать Tort.command`. Если GitHub ZIP не сохранил право запуска, откройте Терминал, введите `bash ` (с пробелом), перетащите файл `Собрать Tort.command` в окно Терминала и нажмите Return.
4. Перенесите `build/Tort.app` в «Программы» и закрепите в Dock. После сборки Терминал не нужен.
5. В настройках введите числовой ID своего профиля и собственный сервисный ключ приложения VK. Убедитесь, что использование данных друзей для этой цели допустимо по актуальным правилам VK и условиям API. Нажмите «Собрать именинников».
6. Для каждого именинника нажмите «Поздравить в VK», проверьте получателя, вставьте текст (⌘V), отправьте самостоятельно и подтвердите отправку в Tort.

## Данные и ограничения

- Запросы чтения отправляются на `https://api.vk.com/method/friends.get` (версия 5.199); ключ передаётся в теле HTTPS-запроса. Приложение не читает переписки, не ставит лайки и не отправляет сообщения.
- При включённом сохранении ключ хранится в Keychain; ID профиля, настройки и идентификаторы отмеченных за текущий день пользователей — в локальных UserDefaults. Список друзей обрабатывается в памяти. Данные не отправляются на сервер разработчика. Текст поздравления помещается в системный буфер обмена по нажатию кнопки.
- Не публикуйте ключ, реальные ответы API, личные данные или скриншоты переписок в Issues. Кнопка «Удалить доступ» удаляет сохранённый ключ и ID; дневные отметки хранятся отдельно.
- Скрытые или недоступные даты не определяются. Полный обход возвращённого списка не означает, что найдены все именинники. Доставка и история сообщений не проверяются. Отметки отражают подтверждение пользователя.
- Прямой переход в настольный VK Messenger/PWA не подтверждён; используйте стандартную HTTPS-ссылку.
- Наличие сервисного ключа и успешный ответ API не заменяют необходимых разрешений. Пользователь должен самостоятельно соблюдать условия VK и требования к обработке персональных данных.
- Сборка локальная, с ad-hoc подписью; готовый нотарифицированный бинарник не распространяется. Иконка генерируется локально с помощью системного emoji; файлы шрифтов и графические ресурсы Apple не включены.
- Неофициальный независимый проект; не связан с VK или Apple.

## Тесты

Из папки исходников:

```sh
swiftc -swift-version 5 Core.swift tests/main.swift -o /tmp/tort-core-tests
/tmp/tort-core-tests
```

Синтетические проверки не отправляют запросов в VK и не выполняют действий с аккаунтом.

## English

Tort is a lightweight, unofficial VK birthday assistant for macOS. It finds friends whose available birthdays match today's date, prepares one of 50 Russian greetings, copies the text and opens the corresponding VK web conversation. The user manually sends and confirms each greeting.

Tested on Intel macOS Monterey 12.7.6 with Xcode 14.2. Download the source, run `Собрать Tort.command` (or invoke it using `bash`), and move `build/Tort.app` into Applications. Enter your own numeric VK profile ID and service access token in Settings. The interface and greetings are in Russian. Apple Silicon is not tested and the current build script targets Intel only.

Tort uses the official read-only `friends.get` endpoint. API access does not imply permission to process personal data: verify applicable VK terms and permissions before use. Tokens are optionally stored in macOS Keychain, while profile ID, preferences and daily manual marks are stored locally. No automatic messages, background agent or developer-operated server. Hidden birthdays are unavailable; message delivery is not verified. The desktop Messenger/PWA route is experimental; use the standard browser route.

Do not submit secrets or personal data in public issues. Source-only distribution; no notarized binary. Not affiliated with VK or Apple.

## License

MIT (see `LICENSE`). Third-party services, trademarks and system emoji remain subject to their own terms.
