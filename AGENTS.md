# «Осколки» — контекст для Codex

2.5D action-RPG на Godot 4.7 (Forward+, GDScript). Бой в духе соулслайков, связанный мир, зеркальные реальности и взросление героя. Начинай с строки таблицы, относящейся к задаче, и открывай конкретные сцены, скрипты и разделы дизайна по мере необходимости.

## Куда смотреть

| Задача | Точки входа |
| --- | --- |
| Запуск и ввод | `project.godot` → `main.tscn` с `RoomManager`, игроком, камерой и HUD. Действия ввода объявлены в `project.godot`. |
| Переходы, зеркала, смерть | `systems/room_manager/room_manager.gd` загружает комнаты и применяет трансформации из `world/mirrors/`. Двери — `world/common/room_door.gd`, чекпоинты — `world/checkpoints/`. |
| Сейв и прогрессия | `systems/progression/game_state.gd` хранит прогресс и сериализует сейв, `player_stats.gd` считает характеристики. Настройки отдельно в `systems/settings.gd`. |
| Игрок и анимация | `actors/player/player.gd` — машина состояний, `player_arms.gd` — процедурные позы оружия, `hero_model.gd` — визуальные клипы. При изменении клипа сверяй игровые тайминги и хват. |
| Враги | `actors/enemies/dummy.gd` — общие состояния и реакции. Конкретные приёмы — в скриптах врагов, визуальные позы и клипы — в `enemy_model.gd`. |
| Урон и снаряжение | `combat/hitboxes/`, `combat/damage/`, `combat/status/`. Оружие описано в `data/weapons/*.tres` через `WeaponData` и `AttackStep` из `combat/weapons/`. Для нового оружия проверь реестры `GameState.WEAPONS` и `ItemCatalog.ITEMS`, а также `tools/ui/make_icons.py`. |
| Комнаты и карта | `world/rooms/` — сцены и раскладка, `world/common/` и `world/traps/` — переиспользуемые компоненты. `systems/world_map/world_map.gd` задаёт размещение комнат, `ui/world_map_view.gd` рисует карту. |
| Интерфейс и звук | `ui/hud.gd`, `ui/level_menu.gd` (осколок и пауза), `ui/equipment_screen.gd`, `ui/start_menu.gd`. Звуки через `Sfx.play(&"id", pos)`, каталог и соглашения в `docs/SOUND_PLAN.md`. |

Автозагрузки объявлены в `project.godot`. `Events` связывает системы сигналами, `GameState` держит сохраняемое состояние, `HitStop` отвечает за паузу удара, `Sfx` — за звук. Общую логику размещай в системах и компонентах. Сцены комнат задают их конфигурацию и раскладку.

## Генерируемые сцены

- Найди владельца сцены через `rg -n '<id комнаты>' tools/levels` или таблицу «Генерируемые сцены» в [CLAUDE.md](CLAUDE.md). Большинство комнат и часть врагов создаются `tools/levels/build_*.py`. Правь генератор и запускай его из корня. `room_001.tscn` и `castle_gallery.tscn` собраны вручную.
- Новую комнату добавь в `WorldMap.ROOMS`. После изменений геометрии, дверей или осколков обнови форму карты сценой `res://tools/world_map/build_map.tscn`.
- Для задач по локациям сверяй порядок работ и распределение файлов в [docs/plans/LOCATIONS_PLAN.md](docs/plans/LOCATIONS_PLAN.md).

## Проверки

PowerShell из корня проекта. Локальный путь к движку — `C:\Program Files\Godot\Godot.exe`.

| Когда | Аргументы Godot |
| --- | --- |
| После добавления или изменения импортируемых ресурсов и UID | `--headless --path . --import` |
| Быстрая проверка разбора GDScript | `--headless --path . res://tools/check_scripts.tscn` → `SCRIPTS: OK (N)` |
| Пересборка формы карты | `--headless --path . res://tools/world_map/build_map.tscn` |
| Сквозной тест игры | `--headless --path . res://tests/smoke_test.tscn` → `RESULT: PASS (0 failures)` |

Для проверки скриптов, карты и смоука задай тайм-ауты 120, 240 и 1500 секунд соответственно. В PowerShell можно запустить Godot через `Start-Process -PassThru -WindowStyle Hidden` с перенаправлением логов и дождаться `WaitForExit(timeoutMs)`. При тайм-ауте заверши только запущенный процесс. Смоук занимает около 16 минут и может зависнуть после `SCRIPT ERROR`. В `tests/smoke_test.gd` ищи нужную проверку по названию механики или функции тура по области. Если проверка временно двигает врага, восстанови его положение и разворот для следующих сценариев.

## Документация и соглашения

- Ссылки `§N` ведут в [GAME_DESIGN.md](GAME_DESIGN.md). При изменении дизайна обнови соответствующий раздел и журнал решений (§14). Текущий этап и управление — в [README.md](README.md).
- Для моделей, рига и клипов начни с [docs/CHARACTER_PIPELINE.md](docs/CHARACTER_PIPELINE.md) и карточки персонажа в [docs/characters/README.md](docs/characters/README.md). Для просмотра есть `tools/characters/character_gallery.tscn` и `clip_viewer.tscn`. Для арта — [docs/ART_PIPELINE.md](docs/ART_PIPELINE.md). Лицензии новых ассетов и инструментов фиксируются в [docs/LICENSES.md](docs/LICENSES.md).
- Тексты игры, документация и комментарии к классам и экспортам — на русском. В GDScript используй табы, при правках сохраняй окончания строк существующего файла. Валюта в интерфейсе — «Отзвуки».
- Перед правками проверь `git status --short` и сохраняй изменения пользователя, в том числе в `.import`. Рабочая ветка — `dev`, стабильная — `main`. Пуш — по просьбе автора.
