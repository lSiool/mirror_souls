r"""Список моделей для страницы «Модели»: что где стоит — из самих комнат, имена и порядок — здесь (tools/gallery/README.md).

Зовёт update.py; список — art/gallery/list.json. Модель без имени не ошибка: покажется под именем файла, место — «Без места».
Свои модели, которых ещё нет в игре, — .glb в art/gallery/add: имя файла и есть подпись.
"""
import glob
import hashlib
import json
import os
import re

NAMES = {
    'chapel_smith': 'Кузнец часовни', 'glassblower': 'Стекольщик', 'herbalist': 'Травница в фартуке', 'hero': 'Герой', 'silent_smith': 'Безмолвный Кузнец',
    'spirit_hand': 'Рука духа Кузнеца', 'werewolf_young': 'Молодой оборотень (модель меняем)', 'poludnitsa': 'Полудница', 'poludnitsa_sickle': 'Серп Полудницы',
    'armor_knight_cuirass': 'Кираса рыцаря', 'armor_militia_boots': 'Сапоги ополченца', 'armor_militia_bracers': 'Наручи ополченца',
    'armor_militia_leather': 'Кожаный доспех ополченца', 'armor_village_clothes': 'Деревенская рубаха', 'armor_village_trousers': 'Деревенские штаны',
    'alembic': 'Перегонный куб', 'chapel_altar': 'Алтарь часовни (черновик)', 'main_mirror': 'Главное Зеркало', 'barrel': 'Бочка', 'cartwheel': 'Тележное колесо', 'chapel': 'Часовня', 'deadtree': 'Мёртвое дерево', 'fence': 'Забор',
    'flasks': 'Склянки', 'glass_counter': 'Прилавок стекольщика', 'glass_furnace': 'Стекольная печь', 'glass_rack': 'Полка со стеклом', 'glass_table': 'Стол стекольщика',
    'figure_tools': 'Инструменты для фигурок', 'flask': 'Склянка в руке', 'glassworks_house': 'Стекольня', 'hammer_smith': 'Молот Кузнеца', 'haystack': 'Стог сена',
    'house_hut': 'Хижина', 'house_narrow': 'Узкий дом', 'house_twostorey': 'Двухэтажный дом', 'ladder_burnt': 'Лестница обгорелая', 'ladder_crypt': 'Лестница склепа',
    'ladder_forest': 'Лестница лесная', 'ladder_iron': 'Лестница железная', 'ladder_mine': 'Лестница копей', 'ladder_village': 'Лестница деревенская',
    'lanternpost': 'Фонарный столб', 'mirror_castle': 'Зеркальный замок (главное меню)', 'save_shard_crystal': 'Осколок: кристалл', 'save_shard_pedestal': 'Осколок: камень',
    'lantern_round': 'Фонарь круглый', 'lantern_square': 'Фонарь гранёный', 'smith_anvil': 'Наковальня', 'smith_barrel': 'Бочка кузни', 'smith_block': 'Колода под наковальню',
    'smith_forge': 'Горн', 'smith_grindstone': 'Точильный камень', 'smith_hammer': 'Молоток', 'smith_helmet': 'Шлем', 'smith_house': 'Кузня', 'smith_long': 'Длинный меч',
    'smith_shield': 'Щит', 'smith_short': 'Короткий меч', 'smith_spear': 'Копьё', 'smith_sword': 'Меч на заточке', 'smith_table': 'Верстак', 'smith_tongs': 'Клещи',
    'smith_toolbeam': 'Балка с инструментом', 'smith_trough': 'Корыто для закалки', 'stool': 'Табурет', 'sword': 'Меч героя', 'truth_mirror': 'Зеркало правды',
    'awning': 'Навес', 'bed': 'Кровать', 'bench': 'Лавка', 'cage': 'Клетка', 'campfire': 'Костёр', 'candlestand': 'Напольный подсвечник', 'cart': 'Телега',
    'cauldron': 'Котёл', 'chandelier': 'Люстра', 'chest_castle': 'Сундук замка', 'chest_common': 'Сундук обычный', 'chest_forest': 'Сундук лесной', 'chest_grave': 'Сундук кладбища',
    'chopblock': 'Колода для дров', 'counter': 'Прилавок', 'crate': 'Ящик', 'crow': 'Ворон', 'crypt': 'Старый склеп на холме', 'crypt2': 'Склеп над катакомбами',
    'donation': 'Ящик пожертвований', 'door': 'Дверь', 'forestward': 'Лесной оберег', 'garlic': 'Чеснок', 'gravecross': 'Каменный крест', 'gravegate': 'Ворота кладбища',
    'gravemirror': 'Плита с зеркалом', 'graveslab': 'Могильная плита', 'hearth': 'Очаг', 'herbbed': 'Грядка травницы', 'herbhouse': 'Дом травницы', 'herbrack': 'Сушилка трав, в игре',
    'herbtable': 'Стол травницы', 'mushroomlog': 'Бревно с грибами', 'pew': 'Скамья часовни', 'pumpjug': 'Ведро и кувшин', 'rocks': 'Камни', 'rootarch': 'Арка из корней',
    'sawhorse': 'Козлы', 'seatlog': 'Бревно у костра', 'shelf': 'Полка', 'signpost': 'Указатель', 'spinwheel': 'Прялка', 'statue': 'Статуя на площади', 'statue2': 'Каменная святая',
    'table': 'Стол', 'washline': 'Бельё на верёвке', 'washtub': 'Корыто для стирки', 'well': 'Колодец', 'woodpile': 'Поленница'}
# место: [имя, комнаты, что добавить руками]
PLACES = [
    ['folk', 'Герой, жители, враги', [], ['herbalist', 'herbalist_plain', 'glassblower', 'chapel_smith', 'hero', 'silent_smith', 'spirit_hand', 'werewolf_young', 'poludnitsa', 'poludnitsa_sickle']],
    ['village', 'Деревня', ['village_hut', 'village_street', 'village_house', 'village_square'], ['chest_common', 'ladder_village']],
    ['yard', 'Двор часовни', ['chapel_yard'], ['smith_hammer', 'smith_helmet', 'smith_sword', 'smith_tongs', 'figure_tools', 'flask', 'truth_mirror', 'lantern_round', 'lantern_square', 'herbrack_tripo']],
    ['chapel', 'Часовня', ['chapel'], []],
    ['grave', 'Кладбище и катакомбы', ['cemetery_gate', 'cemetery', 'catacombs', 'ossuary', 'gravedigger_quarter', 'bell_tower'], ['chest_grave', 'ladder_crypt']],
    ['forest', 'Лес и болото', ['forest_wall', 'fallen_giant', 'root_maze', 'swamp'], ['chest_forest', 'ladder_forest']],
    ['smithy', 'Деревня Кузнеца', ['cursed_village'], ['hammer_smith', 'ladder_burnt']],
    ['fields', 'Поля', ['farmyard', 'rye_field', 'execution_hill', 'mill', 'vegetable_patch', 'threshing_barn'], []],
    ['mines', 'Копи и перевал', ['mine_yard', 'mine_shafts', 'pump_wheel', 'flooded_drift', 'deep_gallery', 'pass_bridge', 'ash_peaks'], ['ladder_mine', 'ladder_iron']],
    ['castle', 'Замок', ['castle_gallery'], ['mirror_castle', 'chest_castle']],
    ['gear', 'Вещи и доспехи', [], ['sword', 'save_shard_crystal', 'save_shard_pedestal', 'armor_knight_cuirass', 'armor_militia_leather', 'armor_militia_bracers', 'armor_militia_boots',
                                    'armor_village_clothes', 'armor_village_trousers']],
]
NEW = {'herbalist', 'herbalist_plain', 'herbrack_tripo', 'crypt2', 'statue', 'herbhouse', 'herbtable', 'herbbed', 'herbrack', 'washline', 'rocks', 'crow', 'pumpjug', 'chest_common', 'chest_castle',
       'chest_forest', 'chest_grave', 'graveslab', 'gravecross', 'gravemirror', 'crypt', 'gravegate', 'mushroomlog', 'forestward', 'rootarch', 'statue2'}

# Исходная картинка модели: prop_<id>_vNN.png из art/concepts/props (последняя), виды <id>_<вид>.jpg из art/concepts/models, остальное — здесь.
VIEWS = {'general': 'общий вид', 'front': 'спереди', 'left': 'слева', 'back': 'сзади', 'right': 'справа'}
C = 'art/concepts/characters/'
REFS = {
    'herbalist': [(f'{C}herbalist/apron_{v}.png', VIEWS[v]) for v in ('front', 'left', 'back', 'right')],
    'herbalist_plain': [(f'{C}herbalist/plain_{v}.png', VIEWS[v]) for v in ('front', 'left', 'back', 'right')],
    'silent_smith': [(C + 'silent_smith_apose_v01.png', 'спереди')], 'poludnitsa': [(C + 'poludnitsa_front_3d.png', 'спереди')],
    'poludnitsa_sickle': [('art/concepts/props/prop_sickle_poludnitsa_v01.png', 'общий вид')], 'werewolf_young': [(C + 'werewolf_young_apose_v01.png', 'спереди')],
    'save_shard_crystal': [('art/concepts/save_shard/save_shard_crystal_ref.jpg', 'общий вид')], 'save_shard_pedestal': [('art/concepts/save_shard/save_shard_pedestal.png', 'спереди')],
    'herbrack_tripo': [('art/concepts/props/village/prop_herbrack_v01.png', 'общий вид')]}


def refs(i):
    found = REFS.get(i) or [(f'art/concepts/models/{i}_{v}.jpg', name) for v, name in VIEWS.items() if os.path.exists(f'art/concepts/models/{i}_{v}.jpg')]
    last = sorted(glob.glob(f'art/concepts/props/**/prop_{i}_v[0-9]*.png', recursive=True))[-1:]
    return found or [(f.replace('\\', '/'), 'общий вид') for f in last]


files = {}
for f in glob.glob('assets/**/*.glb', recursive=True):
    f = f.replace('\\', '/')
    if '/clips/' not in f and '/mannequin/' not in f:
        files[re.sub(r'^prop_', '', os.path.basename(f)[:-4])] = f
used = {}
for f in glob.glob('world/rooms/*.tscn'):
    room = os.path.basename(f)[:-5]
    used[room] = {re.sub(r'^prop_', '', m) for m in re.findall(r'res://assets/[^"]*/([^"/]+)\.glb', open(f, encoding='utf-8').read())}
models = [dict(id=k, file=v, name=NAMES.get(k, k)) for k, v in files.items()]
print('без имени (добавить в NAMES):', [k for k in files if k not in NAMES] or 'нет')
by = {m['id']: m for m in models}
by['herbalist']['goal'] = 90000                   # лицо и пальцы крупно: без упрощения
by['hero']['goal'] = by['glassblower']['goal'] = by['chapel_smith']['goal'] = by['crypt2']['goal'] = 30000
by['herbrack']['goal'] = 45000                    # тонкие пучки рвутся при упрощении
plain = dict(by['herbalist'], id='herbalist_plain', name='Травница без фартука', hide=['Apron'])
rack = dict(id='herbrack_tripo', file=os.path.join(os.environ.get('MS_AI_ROOT', 'C:/Users/stasn/D/AI'), 'models_src/herbalist/rack.glb'), name='Сушилка трав, твоя из Tripo (доделать позже)', goal=25000)
models += [plain] + ([rack] if os.path.exists(rack['file']) else [])
own = [dict(id='own_' + hashlib.md5(os.path.basename(f).encode()).hexdigest()[:8], file=f.replace('\\', '/'), name=os.path.basename(f)[:-4], goal=30000)
       for f in sorted(glob.glob('art/gallery/add/*.glb'))]
models += own
NEW |= {m['id'] for m in own}
known = {m['id'] for m in models}
places = []
for key, name, rooms, extra in PLACES:
    found = [e for e in extra if e in known] + sorted({m for r in rooms for m in used.get(r, ())} - set(extra), key=lambda m: (m not in NEW, NAMES.get(m, m)))
    places.append(dict(id=key, name=name, models=[m for m in found if m in known]))
lost = sorted(known - {m for p in places for m in p['models']} - {m['id'] for m in own})
if own:
    places.append(dict(id='own', name='Добавлено в папку', models=[m['id'] for m in own]))
if lost:
    places.append(dict(id='lost', name='Без места', models=lost))
for m in models:
    m['new'] = m['id'] in NEW
    m['refs'] = refs(m['id'])
print('без исходной картинки (будет снимок модели):', [m['id'] for m in models if not m['refs']])
json.dump(dict(places=places, models=models), open('art/gallery/list.json', 'w', encoding='utf-8', newline='\n'), ensure_ascii=False, indent=1)
print(len(models), 'моделей,', [(p['name'], len(p['models'])) for p in places])
