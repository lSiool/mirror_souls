extends Node
## Глобальная шина событий: системы общаются сигналами, не зная друг о друге.

signal camera_shake_requested(strength: float, duration: float)
## Подсказки клавиш устарели: сменили клавиатуру на геймпад, переназначили клавишу, поменяли размер текста.
signal input_hints_changed
signal mirror_used(portal: MirrorPortal)
## Герой открыл дверь в другую комнату.
signal door_used(door: RoomDoor)
## Босс заметил героя: HUD показывает его здоровье.
signal boss_engaged(boss: Dummy)
## Бой с боссом кончился не его смертью: он ушёл (оборотень услышал зов, §9.2). Музыка боя обрывается.
signal boss_left(boss: Dummy)
## Босс начал вступление (катсцену): арена закрывается, сцена берёт героя до boss_engaged.
signal boss_intro(boss: Dummy)
## Босс меняет фазу (§6.3): у Кузнеца — дух вылетел из тела. Вступает музыка второй фазы.
signal boss_phase_changing(boss: Dummy)
## Кинополосы сверху и снизу экрана: идёт катсцена (рисует Hud).
signal cinematic_bars(on: bool)
## Короткая надпись игроку над подсказкой.
signal message(text: String)
## Флаг мира сменил значение (GameState.set_flag): для мест, которые отвечают на событие сразу.
signal flag_changed(id: StringName, value: bool)
## Мир изменился по флагу (деревня отстроилась, §8.3): менеджер комнаты собирает её заново, герой на месте.
signal room_refresh_requested
## Сохранить игру сейчас (после сюжетной сцены): пишет менеджер комнаты.
signal save_requested
## Спрятать подсказку «[E] …» (идёт диалог или лавка) или вернуть её (рисует Hud).
signal prompt_hidden(on: bool)
signal checkpoint_activated(shard: MirrorShard)
signal player_died
signal echoes_changed(total: int)
## Враг погиб (ещё в дереве): менеджер комнаты запоминает его и выпускает отзвук.
signal enemy_killed(enemy: Dummy)
## Найден редкий предмет: HUD коротко показывает название.
signal item_found(id: StringName)
## Герой взял сразу несколько вещей (одежда и оружие в хижине) — одно окно находки на всё.
signal pack_found(title: String, ids: Array[StringName])
## Отзвуки из находки, сундука или от пленника (не те, что летят с врагов): тоже в окно находки.
signal echoes_found(amount: int)
## Расходники изменились: что лежит в ячейках крестовины или сколько чего осталось (HUD).
signal quick_items_changed
## Сменились стрелы в гнёздах лука, их число или активное гнездо (§6.2).
signal arrows_changed
## Выучено заклинание или сменилась активная ячейка магии (§6.2).
signal spells_changed
## Тип оружия достиг новой ступени мастерства.
signal mastery_step_reached(type: StringName, step: int)
## Стекло разбилось: менеджер комнаты запоминает его по виду (GlassSurface.memory).
signal glass_broken(glass: GlassSurface)
## Разбит предмет (бочка, ящик, кувшин). Комната запоминает его, как стекло.
signal prop_broken(prop: Breakable)
## Уровень-забег (§8.11): герой пересёк линию старта — пошло обрушение.
signal run_started(run: RunLevel)
## Забег окончен — пройден или провален; вход закрыт, не забранное продаёт стекольщик в хабе.
signal run_finished(run: RunLevel)
signal reality_changed(reality: StringName)
signal interact_prompt_changed(text: String)
## Что ещё можно сделать здесь той же кнопкой, если пролистать (PlayerReach.flip); пусто — действие одно.
signal interact_next_changed(text: String)
## Шум в мире (стрела ударилась о стену): враги, не видящие героя, идут проверить.
signal noise_made(position: Vector3, radius: float)
