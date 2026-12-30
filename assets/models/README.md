# Модели животных WordTrail

В 2.23.0 добавлен `moon_wolf` — отдельный спектральный вариант текущего `wolf`.
Сборщик `python tools/art/build_moon_wolf.py` сохраняет геометрию, UV, веса,
48 суставов и восемь родных клипов. Общая текстура — `companions/wolf/wolf_0.png`;
отдельный материал добавляет прозрачность, серебристо-голубое сияние и светлые глаза.
Пять искорок и три втягивающихся шлейфа привязаны к спине, хвосту и ушам без
дополнительных источников света. В магазине используется готовый PNG-портрет.
Это производная того же CC BY 4.0 волка: сведения о blam, встроенной атрибуции
hino, лицензии и изменениях сохранены в `companions/moon_wolf/model-info.json`
и общих авторских сведениях ниже. Оригинальный `wolf.glb` не изменён.

В 2.22.0 `wolf` снова доступен в магазине и для игры. Вместо прежней статической
модели он использует предоставленный `fantasy_wolf_animation.glb`.
Источник для пересборки: `companions/wolf/source/fantasy_wolf_animation.glb`;
команда: `python tools/art/build_fantasy_wolf.py`. Скрипт меняет только внешний
масштаб единиц: геометрия, UV, веса, 48 суставов, текстура и все восемь анимаций
сохранены. Старый `wolf_original.glb` и `.blend` остаются архивными исходниками.
`build_imported_companions.py` также вызывает новый сборщик для `wolf`.

Лицензия нового волка: [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
Автор по данным пользователя: [blam](https://sketchfab.com/Blam577895).
Внутри предоставленного GLB указан [hino](https://sketchfab.com/Slava251114),
источник — [fantasy wolf animation](https://sketchfab.com/3d-models/fantasy-wolf-animation-11c6c9eb79d940ce90aa32cc420ca22c).
Обе атрибуции сохранены в документации, `model-info.json` и окне авторов магазина:
подтвердить связь авторов по доступной странице не удалось.
Анимации из `gray_wolf_northwestern_wolf_rigged_animated.glb` не используются.
Игра сочетает наклон шеи и головы из `Idle01` с родным шаговым циклом; корневое перемещение
и поворот выполняет существующий контроллер, включая круг поиска.


Полный реестр моделей и цены: `data/characters/companion_catalog.gd`.
В магазине доступны `fox`, `rabbit`, `fawn`, `stag`, `arctic_fox`, `pink_rabbit`,
`moon_rabbit`, `moon_fawn`, `golden_stag`, `wolf`, `moon_wolf`
(список `AVAILABLE_IDS`). Все остальные модели сохранены как ресурсы,
их карточки, покупка и выбор отключены.
Лисичка остаётся бесплатным стартовым персонажем; её исходная модель и анимации
не заменяются. Все покупки хранятся по стабильным ID и сохраняются при замене GLB.

| Животное | ID | Действующая модель | Источник |
|---|---|---|---|
| Лисичка | fox | `fox/bake3d-fox-animated.glb` | Прежняя одобренная модель |
| Песець | arctic_fox | `companions/arctic_fox/arctic_fox.glb` + `winter_coat.gdshader` | Отдельная производная оригинальной лисички, локальные изменения формы и материала |
| Зайчик | bunny | `companions/bunny/bunny.glb` | Локальная модель Blender |
| Кролик | rabbit | `companions/rabbit/rabbit.glb` | Ранее предоставленный Wild Rabbit; геометрия и анимации сохранены |
| Рожевий кролик | pink_rabbit | `companions/pink_rabbit/pink_rabbit.glb` + `pink_coat.gdshader` | Отдельный розовый материал и маски, геометрия и общие текстуры прежнего Wild Rabbit |
| Оленятко | fawn | `companions/fawn/fawn.glb` | Новый Spotted Fawn из chital-deer-animal-3d-model-free.zip |
| Олениця | doe | `companions/doe/doe.glb` | low-poly-chital-deer-animal-3d-model-free.zip |
| Олень | stag | `companions/stag/stag.glb` | realistic_stag_deer_animal_3d_model_free.glb |
| Сонячний олень | golden_stag | `companions/golden_stag/golden_stag.glb` + `gold_coat.gdshader` | Клон взрослого оленя с общей текстурой, усиленным золотым сиянием и крупными искорками |
| Щурик | rat | `companions/rat/rat.glb` | low-poly-realistic-rat-3d-model-free.zip |
| Муфлон | mouflon | `companions/mouflon/mouflon.glb` | wild-sheep-animal-3d-model-free.zip |
| Білочка | squirrel | `companions/squirrel/squirrel.glb` | Локальная модель Blender |
| Капібара | capybara | `companions/capybara/capybara.glb` | Локальная модель Blender |
| Вовченя | wolf | `companions/wolf/wolf.glb` | Предоставленный fantasy_wolf_animation.glb, родные клипы; CC BY 4.0 |
| Місячний вовк | moon_wolf | `companions/moon_wolf/moon_wolf.glb` + `moon_wolf_coat.gdshader` | Отдельная призрачная производная текущего волка, общая текстура и родные анимации; CC BY 4.0 |
| Ведмежатко | bear_cub | `companions/bear_cub/bear_cub.glb` | Локальная модель Blender |
| Мавпеня | monkey | `companions/monkey/monkey.glb` | Локальная модель Blender |
| Панденя | panda | `companions/panda/panda.glb` | Локальная модель Blender |
| Ягуарчик | jaguar | `companions/jaguar/jaguar.glb` | Локальная модель Blender |

## Структура новых импортов

Исходные загрузки размещайте в `companions/<id>/source/` с `.gdignore`, а в
импортируемых папках оставляйте подготовленные игровые GLB. Исключение файла
в `export_presets.cfg` не отключает его импорт: Godot всё равно извлекает
текстуры и проверяет материалы. Ненужные исходные загрузки волков и их
автоматически извлечённые текстуры из корня `assets/models` удалены.

Для `fawn`, `doe`, `stag`, `rat`, `mouflon` (и архивного волка):

- `<id>.glb` — игровой скелет, скин, встроенные текстуры и нейтральный `Idle`.
- `<id>_albedo.jpg`, дополнительные карты PNG и `.import` — извлечённые Godot текстуры.
- `model-info.json` — бюджет геометрии, кости, контрольные точки, происхождение и SHA256.
- `source/<id>_original.glb` — сохранённая исходная поверхность с нормализованными
  масштабом/осью и оптимизированными текстурами; густая геометрия волка сохранена здесь.
- `source/<id>.blend` — готовая редактируемая модель с костями, весами и упакованными текстурами.
- `source/provenance.json` — имя загруженного архива/GLB, SHA256 исходного GLB,
  преобразования и имеющиеся сведения об авторе.
- `source/.gdignore` — исходники не импортируются Godot и не попадают в APK.

Загруженные модели были статическими: скелеты, веса и игровые анимации подготовлены
в проекте. Ось GLB: +Y вверх, +Z вперёд; подошвы — около Y=0.
С 2.8.2 щурик переведён на четыре лапы на основе прежней поверхности. Его
29-костный скелет включает восемь подвижных участков хвоста. Неизменяемая
исходная привязка хранится в `rat/source/rat_seated_reference.blend`;
`tools/art/repose_rat.py` создаёт `rat_quadruped_base.glb` перед основной сборкой.
Перенос сохраняет текстуру и UV; сведения о преобразовании — `repose-info.json`.
У архивного волка была выпрямлена ось шеи/корпуса и добавлен замкнутый `WolfShadowProxy`
(~10 тысяч треугольников). Импортёр `animal_post_import.gd` оставляет оболочке
только отбрасывание тени, а видимой шерсти отключает его. В импортированном
скелете волка Godot добавляет служебную `neutral_bone` к 22 анатомическим костям.
Рога оленей следуют за головой.
В 2.8.3 у взрослого оленя исправлена привязка живота к корпусу: профиль
`stag.torso_binding` задаёт плавный переход к плечам и бёдрам, чтобы кожа
не расходилась при движении ног. Исходная поверхность и UV сохранены.
Волк из архива имеет пятнистую шерсть и выраженную гриву: это фэнтезийный облик.

Сборка всех шести животных:

```powershell
& 'D:\Work\Blender Foundation\Blender 5.3\blender.exe' --background --disable-autoexec --python-exit-code 1 --python tools/art/build_imported_companions.py
# Только выбранные:
& 'D:\Work\Blender Foundation\Blender 5.3\blender.exe' --background --disable-autoexec --python-exit-code 1 --python tools/art/build_imported_companions.py -- fawn wolf
```

Геометрия создаётся из сохранённых исходников; генератор не пересоздаёт животных
из примитивов. Профили: `tools/art/imported_companion_profiles.json`.
Портреты: `tools/previews/companion_portraits.gd`; движения:
`tools/previews/companion_gameplay_preview.gd -- <id> ...`.
Прежние `build_organic_companions.py`, `build_organic_fawn.py` и каталоги вне
`companions/` сохранены для истории и отдельных художественных экспериментов.
Их запуск перегенерирует старые ресурсы, а не новые реалистичные импорты.

## Атрибуция

Все семь предоставленных реалистичных моделей — **iRahulRajput**, лицензия
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/): оленёнок, оленица,
взрослый олень, щурик, муфлон, волчонок и Wild Rabbit (кролик).
Общее авторство и лицензию подтвердил пользователь.
[Страница автора](https://sketchfab.com/rt699448).

**Realistic (Stag) Deer animal 3d model free**:
[страница взрослого оленя](https://sketchfab.com/3d-models/realistic-stag-deer-animal-3d-model-free-f27d14c45f2848059377cb9d7d35334f).
Названия остальных загруженных архивов сохранены в таблице выше и в
`source/provenance.json` каждой модели.

Изменения WordTrail: масштаб и направление, оптимизация текстур и геометрии,
выравнивание головы и корпуса, скелеты, веса и игровые анимации.
Атрибуция всех семи моделей также доступна внизу крамницы. Сведения об авторе,
лицензии и изменениях сохранены в `model-info.json` и `source/provenance.json`;
генераторы переносят их при повторной сборке моделей.

## Пока без предоставленной реалистичной замены

Лисичка (оставлена намеренно), зайчик, белочка, капибара, медвежонок,
обезьянка, панда и ягуар. У них остаются прежние модели; это не означает,
что их стиль нужно менять. Кролик уже использует предоставленную текстурированную модель.
