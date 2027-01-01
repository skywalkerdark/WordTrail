# Полная тестовая игра с локальным бэкендом

WordTrail Local содержит обычное главное меню, курсы, игровые уровни, магазин,
настройки и аккаунты из текущей ветки. Она устанавливается отдельным приложением
`com.pussycode.wordtrail.local`. Основная WordTrail и диагностический Benchmark
сохраняются. Сохранения тестовой игры отдельные; обновление через `adb install -r`
сохраняет их. Обычная сцена запуска — scenes/bootstrap.tscn.

Курсы и аккаунты в APK направлены на `http://127.0.0.1:18080`.
`127.0.0.1` на телефоне подключается к порту ПК через `adb reverse`.
Настройки API, package ID и имени изменяются только на время экспорта и
восстанавливаются даже при ошибке сборки. Обычный APK продолжает использовать VPS.
Код игры и номер версии этим инструментом не изменяются.

Из PowerShell в корне D:\Work\Games\WordTrail:

```powershell
# Бэкенд должен работать на ПК на порту 18080.
# Если нужно запустить его: из каталога WordTrailBackend выполнить docker compose up -d.

# Собрать отдельную полноценную debug-игру. Godot определяется автоматически.
& ..\WordTrailBackend\.venv\Scripts\python.exe tools/dev/export_local_android.py

# Подключить телефон по USB, разрешить отладку и установить APK.
adb devices
adb reverse tcp:18080 tcp:18080
adb install -r builds/android/WordTrail-Local.apk

# Открыть тестовую игру.
adb shell monkey -p com.pussycode.wordtrail.local -c android.intent.category.LAUNCHER 1
```

Нужны установленный Godot с Android export templates, настроенные Android SDK/Java,
Python и adb в PATH. Можно явно задать `$env:GODOT_EXECUTABLE`.
Секреты release-подписи не нужны: используется debug-сборка.

Локальный backend должен выдавать ссылки на файлы с тем же адресом:
`WORDTRAIL_PUBLIC_ORIGIN=http://127.0.0.1:18080` в его локальном .env.
На VPS эту настройку менять не нужно.

Для работы с сервером телефон должен быть подключён к ПК, backend запущен,
а USB-проброс активен. После переподключения кабеля, перезагрузки телефона
или перезапуска adb повторить `adb reverse tcp:18080 tcp:18080`.
Загруженные курсы и локальная игра доступны офлайн.

Логи сборки: .godot/verification/ci/local-android-import.log и
.godot/verification/ci/local-android-export.log. Для изменения порта используется
`--api=http://127.0.0.1:18081` и соответствующая команда adb reverse.
