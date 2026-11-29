# Как выложить «Зимний раннер» на itch.io

Выкладывать нужно со своего аккаунта itch.io — это займёт минут 15. Всё, что нужно, лежит здесь:

| Файл | Куда |
|---|---|
| `cover.png` (630×500) | Cover image — картинка в каталоге itch |
| `header.png` (960×300) | Шапка страницы (Edit theme → Banner) |
| `page.md` | Текст страницы, теги и поля |
| `art.html` | Исходник картинок: открой в браузере `art.html?kind=cover` или `?kind=header`, ПКМ → «Сохранить» |

## 1. Скачай сборки

Открой https://github.com/Wateroflord/winter-runner/releases/latest и скачай:

- `Winter-Runner-Windows.zip` — для ПК (архив с игрой, установщик не нужен);
- `Winter-Runner-arm64-v8a.apk` — для Android (подходит почти всем телефонам с 2017 года).

## 2. Создай страницу

1. Войди на https://itch.io → справа вверху стрелка у аватарки → **Upload new project**.
2. **Title**: `Winter Runner`. **Project URL** станет `wateroflord.itch.io/winter-runner` (или как зовут твой аккаунт).
3. **Short description**, **Classification**, **Kind of project**, **Release status**, **Pricing** — из `page.md`.
4. **Uploads → Upload files**:
   - `Winter-Runner-Windows.zip` → поставь галочку **Windows**;
   - `Winter-Runner-arm64-v8a.apk` → поставь галочку **Android**.
5. **Description** — вставь английский текст из `page.md` (и русский ниже, если хочешь).
6. **Genre**, **Tags**, **AI generation disclosure**, **Input** и прочее — из таблицы в `page.md`.
7. **Cover image** → `cover.png`.
8. **Screenshots** — 3–5 штук (см. ниже).
9. **Visibility & access** → сначала **Draft**, нажми **Save & view page**, посмотри. Всё ок — поменяй на **Public**.
10. Красота: на странице игры **Edit theme** → Banner → `header.png`, цвета фона можно взять тёмно-синие (`#0A1020`), ссылки — `#7FD8FF`.

## 3. Скриншоты

Лучше настоящие из игры. На ПК: запусти раннер, `Win + Shift + S` → «Окно». Что снять:

1. Обычный забег в зимнем лесу с северным сиянием.
2. Ледяная пещера (после 1000 м).
3. Бой с боссом — полоска босса и летящие снежки.
4. Магазин с героями.
5. «Забег дня» с призраками друзей (если есть сервер Winter Chat).

## Обновления

Когда выйдет новая версия в хабе — на itch в **Edit game → Uploads** удали старые файлы и загрузи новые,
затем **Devlogs → New devlog** коротко напиши, что нового (можно взять текст из новостей Winter Hub).
