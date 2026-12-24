# Автоматические Android-релизы WordTrail

Каждый push в `main` запускает `.github/workflows/beta-release.yml`.
Успешная проверка обновляет предварительный релиз **WordTrail Beta** прямо
в публичном репозитории `skywalkerdark/WordTrail`.

Постоянная ссылка на APK:

https://github.com/skywalkerdark/WordTrail/releases/download/beta/WordTrail-Beta.apk

До первой успешной публикации ссылка недоступна. В последующих сборках файл
заменяется; тег `beta` переносится на исходный коммит этой сборки. Это один
обновляемый канал, а не отдельный релиз для каждого коммита. Стабильные релизы
с другими тегами не затрагиваются. Дополнительно APK хранится в артефактах
соответствующего запуска Actions 14 дней.

## Что настроить один раз

1. Открыть **WordTrail → Settings → Secrets and variables → Actions** и добавить
   четыре **Repository secrets**:

   | Secret | Значение |
   | --- | --- |
   | `ANDROID_KEYSTORE_BASE64` | Содержимое файла ключа подписи в Base64 |
   | `ANDROID_KEYSTORE_PASSWORD` | Пароль хранилища ключей |
   | `ANDROID_KEY_ALIAS` | Псевдоним ключа внутри хранилища |
   | `ANDROID_KEY_PASSWORD` | Пароль самого ключа |

   Встроенный Android-экспорт Godot требует одинаковых паролей хранилища и ключа.
   Используется ключ **WordTrail**; ключ HomeWatch переносить не требуется.

   Чтобы скопировать Base64 выбранного ключа в буфер обмена в PowerShell:

   ```powershell
   $wordTrailKeystore = 'C:\путь\к\ключу\wordtrail-release.jks'
   [Convert]::ToBase64String([IO.File]::ReadAllBytes($wordTrailKeystore)) | Set-Clipboard
   ```

   Затем вставить буфер в значение `ANDROID_KEYSTORE_BASE64` на GitHub.
   Не добавлять ключ или его Base64 в файлы репозитория.

2. Выбрать ключ с учётом уже установленной игры. Обновление с сохранением
   прогресса требует **той же подписи** и большего Android `versionCode`.
   До CI использовалась команда `--export-debug`; путь к её ключу можно
   проверить в Godot: **Editor → Editor Settings → Export → Android → Debug Keystore**.
   На текущем ПК это
   `C:\Users\Professional\AppData\Roaming\Godot\keystores\debug.keystore`.
   Для обычного отладочного ключа Godot alias — `androiddebugkey`, пароли —
   `android`; если ключ настраивался вручную, нужны его реальные значения.
   При переходе на новый постоянный release-ключ Android потребует переустановку;
   локальный прогресс при удалении игры теряется.

3. Убедиться, что Actions разрешены в **Settings → Actions → General**.
   Workflow сам запрашивает `contents: write` для встроенного `GITHUB_TOKEN`.
   Отдельный PAT, `RELEASES_TOKEN` и отдельный репозиторий релизов **не нужны**.

   Если `main` защищена правилами, они должны разрешать служебному workflow
   запись счётчика сборок. Защита тега `beta`, если она есть, должна разрешать
   его обновление. Если действующая политика запрещает такие действия через
   `GITHUB_TOKEN`, понадобится согласованное исключение или GitHub App;
   отключать защиту всей ветки не требуется.

4. Отправить коммит с workflow в `main` после настройки secrets:

   ```powershell
   git push origin main
   ```

   На вкладке **Actions → Android Beta Release** проверить первый запуск.
   Повторный запуск без нового коммита: **Run workflow → Branch: main**.
   Публикация с других веток отключена.

## Что проверяет workflow

- Версии в `project.godot` и Android-пресете совпадают.
- Скачаны Godot **4.7.2 stable** и соответствующий Android release-шаблон,
  проверенные по официальным SHA-512. Загрузки кэшируются.
- Используются Java 17, Android SDK 35 и build-tools 35.0.1.
  `android-actions/setup-android@v4` явно устанавливает Command-line Tools 16
  (12266719), нужные SDK-пакеты и добавляет `sdkmanager` в `PATH`.
  Перед настройкой Godot проверяются `sdkmanager`, `adb`, `apksigner` и `aapt`:
  workflow не зависит от наличия этих команд в исходном образе runner.
  Проект экспортирует готовый APK без Gradle и сборки нативного движка.
- Проходят проверки CI-скриптов, импорт ресурсов и все `tests/*_test.gd`.
  Ошибки Godot считаются провалом даже при нулевом коде завершения процесса.
- Резервируется новый Android `versionCode`, восстанавливается временный
  ключ из secret и собирается `--export-release`.
- `apksigner` проверяет подпись; `aapt` и CI-скрипт проверяют пакет,
  версию, номер сборки и ARM64. Только затем обновляется релиз.

Ключ удаляется отдельным шагом `always()` и не попадает в артефакты.
Если любая проверка или экспорт завершились ошибкой, существующий APK
в релизе не заменяется.

## Номера сборок и версии

Версия приложения остаётся в `project.godot` и `export_presets.cfg`.
При подключении CI игровой процесс не менялся: версия **2.0.0**,
исходный Android `version/code` — **15**.

`release-build-number.txt` содержит последний зарезервированный номер CI,
начальное значение — **15**. Первая CI-сборка получит **16**, если к тому моменту
в исходниках не появится больший код. Новый номер всегда больше счётчика
и кода Android как в собираемом коммите, так и в актуальной `origin/main`.

Подобно HomeWatch, резервирование создаёт в `main` отдельный коммит
`chore(release): reserve Android build … [skip ci]`.
Он меняет только счётчик. Служебный push через `GITHUB_TOKEN` не запускает
новую цепочку сборок; `[skip ci]` также отмечает назначение этого коммита.
Все публикации Android должны использовать общий concurrency group
`wordtrail-android-release-numbering` и один скрипт резервирования.

Номер применяется к пресету только на время экспорта, а собирается исходный
коммит, запустивший workflow. При повторном запуске номер увеличивается снова.
После неудачной сборки возможны пропуски номеров — их не переиспользуют.

Перед следующими локальными изменениями выполнять `git pull --ff-only`,
чтобы получить служебные коммиты. При повышении версии приложения исходный
`version/code` нужно поставить выше как прежнего кода пресета, так и полученного
счётчика. Локальный debug-APK со старым кодом 15 не установится поверх CI-сборки
16+ обычным `adb install -r`; для локального обновления тоже нужен больший код
и та же подпись.

## Локальная проверка инфраструктуры

Из корня проекта:

```powershell
python -B -m unittest discover -s tools/ci -p "test_*.py" -v
python -B tools/ci/godot_ci.py metadata
.\tools\run_tests.ps1
```

Проверки резервирования используют временные локальные Git-репозитории
и не обращаются к GitHub. Для них нужны Git и Bash (на Windows — Git for Windows).
Кроссплатформенный runner можно проверить отдельно:

```powershell
$env:GODOT_EXECUTABLE = 'D:\путь\к\godot_console.exe'
python -B tools/ci/godot_ci.py test
```

Логи импорта и игровых тестов сохраняются в `.godot/verification/ci/`.

Требования к SDK и паролям подписи: [официальная документация Godot 4.7](https://docs.godotengine.org/en/4.7/tutorials/export/exporting_for_android.html).
