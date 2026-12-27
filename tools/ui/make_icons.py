"""Заглушки значков и рамок HUD (§8.12) в SVG: потёртый тёмный металл, шипы, готика.
Финальные значки — нарисованные картинки в стиле референса автора; каждая — свой файл с тем же
именем, код их не различает. Запуск из корня проекта: python tools/ui/make_icons.py
"""
from pathlib import Path

ICONS = Path("assets/ui/icons")
HUD = Path("assets/ui/hud")

METAL = """<linearGradient id="m" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#8d877f"/><stop offset="0.45" stop-color="#4a4641"/><stop offset="1" stop-color="#1e1c1a"/></linearGradient>"""
METAL_H = """<linearGradient id="mh" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#8a847c"/><stop offset="0.5" stop-color="#3e3a36"/><stop offset="1" stop-color="#1a1816"/></linearGradient>"""

# Значок: id → (фон внутри рамки, рисунок). Рисунок в квадрате 64×64, рамка по краю.
STICK = '<path d="M18 50 L 46 14" stroke="#9c7a52" stroke-width="7" stroke-linecap="round"/><path d="M20 47 L 44 17" stroke="#d1ad80" stroke-width="1.4" stroke-opacity="0.7"/>'
SWORD = '<path d="M46 14 L 24 42" stroke="#d9dde2" stroke-width="4" stroke-linecap="round"/><path d="M18 36 L 30 48" stroke="#a08a60" stroke-width="3.5" stroke-linecap="round"/><path d="M24 42 L 16 52" stroke="#5e4530" stroke-width="4" stroke-linecap="round"/>'
HAMMER = '<path d="M28 54 L 38 22" stroke="#8a7b6a" stroke-width="4" stroke-linecap="round"/><path d="M22 16 L 50 24 L 47 32 L 19 24 Z" fill="#a9adb3" stroke="#e5e7ea" stroke-width="1"/>'
# Новое оружие героя (2026-11-30): двуручный меч, топор, кинжал, факел-дубина.
GREATSWORD = '<path d="M50 10 L 22 44" stroke="#d9dde2" stroke-width="5" stroke-linecap="round"/><path d="M14 36 L 30 52" stroke="#a08a60" stroke-width="3.5" stroke-linecap="round"/><path d="M22 44 L 12 56" stroke="#5e4530" stroke-width="5" stroke-linecap="round"/>'
AXE = '<path d="M22 54 L 40 16" stroke="#8a6a48" stroke-width="4" stroke-linecap="round"/><path d="M36 12 Q 52 14 50 30 L 40 24 Z" fill="#a9adb3" stroke="#e5e7ea" stroke-width="1"/>'
DAGGER = '<path d="M42 20 L 30 36" stroke="#d9dde2" stroke-width="3.5" stroke-linecap="round"/><path d="M24 32 L 34 42" stroke="#a08a60" stroke-width="3" stroke-linecap="round"/><path d="M30 36 L 24 44" stroke="#5e4530" stroke-width="3.5" stroke-linecap="round"/>'
TORCH = ('<path d="M24 54 L 38 24" stroke="#6a4a2c" stroke-width="5" stroke-linecap="round"/><rect x="34" y="18" width="9" height="9" rx="2" fill="#4a3424" transform="rotate(25 38 22)"/>'
         '<path d="M40 6 Q 49 15 41 22 Q 33 15 40 6 Z" fill="#f08a3a" stroke="#ffd29a" stroke-width="0.8"/>')
SHIELD = '<circle cx="32" cy="32" r="18" fill="#6f5532" stroke="#c9a46a" stroke-width="3"/><circle cx="32" cy="32" r="7" fill="#8f7346" stroke="#e0c08a" stroke-width="1.5"/>'
BOW = '<path d="M22 12 Q 50 32 22 52" fill="none" stroke="#c9b99c" stroke-width="3.5" stroke-linecap="round"/><path d="M22 12 V 52" stroke="#e8dcc6" stroke-width="1.2"/><path d="M14 32 H 46" stroke="#c9b99c" stroke-width="2"/>'
FLASK = '<rect x="27" y="10" width="10" height="7" rx="1.5" fill="#7a5638"/><path d="M28 17 h8 v8 a14 14 0 1 1 -8 0 z" fill="#c8d3d9" fill-opacity="0.18" stroke="#c7d2d8" stroke-opacity="0.6" stroke-width="1.4"/><path d="M19 38 q 6 -3 13 0 t 13 0 a 13 13 0 0 1 -26 0 z" fill="#a51e22"/><path d="M23 30 a 10 10 0 0 1 6 -4" stroke="#ffffff" stroke-width="2" stroke-linecap="round" fill="none" opacity="0.6"/>'
POTENCY = FLASK + '<path d="M44 14 l 3 6 l 6 1 l -4 4 l 1 6 l -6 -3 l -6 3 l 1 -6 l -4 -4 l 6 -1 z" fill="#9fe0cf" opacity="0.85"/>'
GLASS = '<path d="M32 10 L 48 28 L 40 54 L 22 50 L 16 26 Z" fill="#7fa6cc" fill-opacity="0.45" stroke="#dbeeff" stroke-width="1.5"/><path d="M32 10 L 30 50 M16 26 L 48 28" stroke="#dbeeff" stroke-opacity="0.5"/>'
CLEAR = '<path d="M32 10 L 48 28 L 40 54 L 22 50 L 16 26 Z" fill="#e8f4ff" fill-opacity="0.25" stroke="#ffffff" stroke-width="1.5"/><path d="M24 22 L 30 18" stroke="#ffffff" stroke-width="2" stroke-linecap="round"/>'
SLOT = '<polygon points="32,10 46,32 32,54 18,32" fill="none" stroke="#dbeeff" stroke-width="2.4"/><polygon points="32,20 39,32 32,44 25,32" fill="#b8dbff" opacity="0.6"/>'
RECIPE = '<rect x="18" y="12" width="28" height="40" fill="#b9a780" stroke="#5e4c30" stroke-width="1.5"/><path d="M23 22 H 41 M23 30 H 41 M23 38 H 35" stroke="#5e4c30" stroke-width="2"/><path d="M36 44 L 44 36 L 47 39 L 39 47 Z" fill="#6b6f75"/>'
ECHO = '<path d="M32 10 C 40 22 46 30 46 38 A 14 14 0 0 1 18 38 C 18 30 24 22 32 10 Z" fill="#b8dbff" fill-opacity="0.7" stroke="#e2f1ff" stroke-width="1.5"/>'
NOTE = '<path d="M18 14 H 42 L 46 18 V 50 H 18 Z" fill="#c9bb98" stroke="#5e4c30" stroke-width="1.5"/><path d="M23 24 H 41 M23 31 H 41 M23 38 H 37" stroke="#5e4c30" stroke-width="1.6"/>'
MUD = '<path d="M14 42 q 6 -5 12 0 t 12 0 t 12 0 V 52 H 14 Z" fill="#3b2a18"/><path d="M27 14 v 18 l -6 6 h 18 v -6 l -4 -2 v -16 z" fill="#8f8172"/><path d="M14 42 q 6 -5 12 0 t 12 0 t 12 0" stroke="#8a6a3a" stroke-width="2.5" fill="none"/>'
REGEN = '<path d="M32 12 C 40 24 46 31 46 38 A 14 14 0 0 1 18 38 C 18 31 24 24 32 12 Z" fill="#5f9e84"/><path d="M32 30 V 46 M24 38 H 40" stroke="#e6f4ee" stroke-width="3" stroke-linecap="round"/>'
STAFF = '<path d="M20 54 L 42 16" stroke="#6e5034" stroke-width="5" stroke-linecap="round"/><circle cx="44" cy="13" r="6" fill="#b8dbff" fill-opacity="0.75" stroke="#e8f4ff" stroke-width="1.5"/>'
GLINT = '<path d="M32 8 L 36 28 L 56 32 L 36 36 L 32 56 L 28 36 L 8 32 L 28 28 Z" fill="#fff6dc" stroke="#ffffff" stroke-width="1"/><circle cx="32" cy="32" r="5" fill="#ffffff"/>'
# Климат комнаты (§8.2): холод, жара и «согрелся» у огня.
COLD = ('<path d="M32 10 V 54 M13 21 L 51 43 M51 21 L 13 43" stroke="#9fd0ef" stroke-width="3.2" stroke-linecap="round"/>'
        '<path d="M26 14 L 32 20 L 38 14 M26 50 L 32 44 L 38 50" stroke="#dff1fb" stroke-width="2.4" stroke-linecap="round" fill="none"/>')
HEAT = ('<circle cx="32" cy="24" r="9" fill="#e9a23a"/><path d="M32 8 V 11 M32 37 V 40 M16 24 H 19 M45 24 H 48 M21 13 L 23 15 M43 13 L 41 15" stroke="#ffd27a" stroke-width="2.6" stroke-linecap="round"/>'
        '<path d="M16 46 q 4 -4 8 0 t 8 0 t 8 0 t 8 0 M16 54 q 4 -4 8 0 t 8 0 t 8 0 t 8 0" stroke="#d0601e" stroke-width="2.6" stroke-linecap="round" fill="none"/>')
WARM = ('<path d="M32 10 C 40 20 44 26 40 34 C 46 32 46 40 42 46 A 12 12 0 0 1 22 46 C 18 40 20 32 26 30 C 26 22 30 16 32 10 Z" fill="#e2792c"/>'
        '<path d="M32 30 C 36 36 37 40 35 44 A 5 5 0 0 1 29 44 C 27 40 29 35 32 30 Z" fill="#ffd27a"/>')
UNKNOWN = '<circle cx="32" cy="32" r="12" fill="none" stroke="#8a847c" stroke-width="2" stroke-dasharray="4 3"/>'

# Боевые расходники (§6.2): без квадратной рамки — лежат в ромбе крестовины HUD.
KNIFE = '<path d="M47 13 L 30 36 L 34 39 Z" fill="#d9dde2" stroke="#f2f4f6" stroke-width="0.8"/><path d="M30 36 L 34 39" stroke="#6b6f75" stroke-width="2.4"/><path d="M31 38 L 20 51" stroke="#5e4530" stroke-width="4" stroke-linecap="round"/><circle cx="19" cy="52" r="2.4" fill="#8a7b6a"/>'
AXE = '<path d="M22 54 L 40 18" stroke="#7a5a3a" stroke-width="4.5" stroke-linecap="round"/><path d="M34 16 Q 50 14 52 30 Q 44 26 38 30 Z" fill="#a9adb3" stroke="#e5e7ea" stroke-width="1"/>'
FIRE = ('<rect x="28" y="12" width="8" height="8" rx="1.5" fill="#7a5638"/><path d="M32 6 q 4 3 0 7 q -3 -3 0 -7" fill="#ffb040"/>'
        '<path d="M29 20 h6 v6 a13 13 0 1 1 -6 0 z" fill="#c8d3d9" fill-opacity="0.2" stroke="#c7d2d8" stroke-opacity="0.6" stroke-width="1.4"/>'
        '<path d="M20 40 q 6 -3 12 0 t 12 0 a 12 12 0 0 1 -24 0 z" fill="#d0601e"/><path d="M26 44 q 6 -6 12 0" stroke="#ffd27a" stroke-width="1.6" fill="none"/>')


def flask(liquid, emblem="", glow=None):
    """Склянка-заглушка цветом листа автора: пробка, стекло, жидкость и знак на стекле."""
    shine = f'<circle cx="32" cy="40" r="15" fill="{glow}" opacity="0.25"/>' if glow else ""
    return (f'{shine}<rect x="28" y="12" width="8" height="8" rx="1.5" fill="#7a5638"/>'
            '<path d="M29 20 h6 v6 a13 13 0 1 1 -6 0 z" fill="#c8d3d9" fill-opacity="0.2" stroke="#c7d2d8" stroke-opacity="0.6" stroke-width="1.4"/>'
            f'<path d="M20 40 q 6 -3 12 0 t 12 0 a 12 12 0 0 1 -24 0 z" fill="{liquid}"/>{emblem}'
            '<path d="M24 31 a 9 9 0 0 1 5 -3.5" stroke="#ffffff" stroke-width="1.8" stroke-linecap="round" fill="none" opacity="0.55"/>')


POISON = flask("#6a2a86", '<circle cx="32" cy="41" r="3.2" fill="#d8d0c0"/><rect x="30" y="43" width="4" height="3" fill="#d8d0c0"/>'
               '<path d="M22 14 q 3 -5 6 -1 M38 12 q 4 -4 6 1" stroke="#a070c0" stroke-width="1.6" fill="none" opacity="0.8"/>')
ACID = flask("#7ac21c", '<path d="M26 50 v 5 M33 51 v 6 M39 50 v 4" stroke="#9be030" stroke-width="2" stroke-linecap="round"/>', "#9be030")
HOLY = flask("#c9a85a", '<path d="M32 33 v 16 M26.5 38 h 11" stroke="#fff3c8" stroke-width="2.6" stroke-linecap="round"/>', "#ffe9a8")
TAR = flask("#141110", '<path d="M24 44 q 2 6 4 1 M36 46 q 2 7 4 0" stroke="#3a2c1a" stroke-width="2" fill="none"/>'
            '<path d="M28 20 q -3 4 0 6 M36 20 q 3 3 0 6" stroke="#2a2018" stroke-width="2.2" fill="none"/>')
CONSUMABLES = {"throwing_knife": KNIFE, "throwing_axe": AXE, "fire_flask": FIRE, "poison_flask": POISON,
               "acid_flask": ACID, "holy_flask": HOLY, "tar_flask": TAR}

# Стрелы у лука (§6.2) и состояния от склянок (ряд эффектов HUD).
ARROW = ('<path d="M16 48 L 46 18" stroke="#9c7a52" stroke-width="3" stroke-linecap="round"/>'
         '<path d="M46 18 L 40 19 L 45 24 Z" fill="#d9dde2" stroke="#d9dde2" stroke-width="2"/>'
         '<path d="M16 48 l -3 -6 M16 48 l 6 3 M20 44 l -3 -6 M20 44 l 6 3" stroke="#c9b99c" stroke-width="1.6"/>')
FIRE_ARROW = ARROW + '<path d="M47 8 q 8 6 1 15 q -4 -2 -6 -6 q 0 -5 5 -9" fill="#ff9a30"/><path d="M46 13 q 3 3 1 7 q -2 -2 -2 -4" fill="#ffe08a"/>'
POISON_ARROW = ARROW + '<circle cx="48" cy="14" r="5" fill="#6a2a86"/><circle cx="48" cy="14" r="2" fill="#b98ad0"/>'
TAR_ARROW = ARROW + '<path d="M44 10 q 6 4 4 10 q -3 2 -6 -1 q -2 -5 2 -9" fill="#1a1512" stroke="#4a3a2c" stroke-width="1"/>'
POISONED = ('<path d="M32 12 C 40 24 46 31 46 38 A 14 14 0 0 1 18 38 C 18 31 24 24 32 12 Z" fill="#6a2a86"/>'
            '<circle cx="32" cy="37" r="5" fill="#d8d0c0"/><rect x="29.5" y="40" width="5" height="4" fill="#d8d0c0"/>'
            '<circle cx="30" cy="36.5" r="1.2" fill="#2a1030"/><circle cx="34" cy="36.5" r="1.2" fill="#2a1030"/>')
BURNING = ('<path d="M32 10 C 42 22 46 30 44 40 A 12 12 0 0 1 20 40 C 18 32 24 28 26 20 C 28 26 30 28 32 28 C 32 22 30 16 32 10 Z" fill="#e0601c"/>'
           '<path d="M32 30 C 36 36 38 40 36 44 A 5 5 0 0 1 28 44 C 27 40 30 36 32 30 Z" fill="#ffd27a"/>')
CORRODED = ('<path d="M18 16 H 46 V 34 Q 46 48 32 54 Q 18 48 18 34 Z" fill="#5c6066" stroke="#8a8f96" stroke-width="1.5"/>'
            '<path d="M24 22 q 3 6 0 10 M34 18 q 4 8 1 14 M40 26 q 2 5 -1 8" stroke="#9be030" stroke-width="2.4" fill="none" stroke-linecap="round"/>')
TARRED = ('<path d="M14 40 q 6 -6 12 0 t 12 0 t 12 0 V 52 H 14 Z" fill="#141110"/>'
          '<path d="M24 14 v 20 q 0 4 3 4 M40 14 v 16 q 0 6 -3 6" stroke="#2a2018" stroke-width="5" stroke-linecap="round" fill="none"/>'
          '<path d="M18 44 q 4 -3 8 0" stroke="#5a4a36" stroke-width="1.6" fill="none"/>')


def loose(art):
    """Значок без рамки: прозрачный фон и мягкая тень, чтобы рисунок читался на тёмном ромбе."""
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64">
<defs><filter id="s" x="-20%" y="-20%" width="140%" height="140%"><feDropShadow dx="1" dy="2" stdDeviation="1.4" flood-color="#000000" flood-opacity="0.8"/></filter></defs>
<g filter="url(#s)">{art}</g>
</svg>
"""


FACETS = {
    "facet_youth": ("#2a2416", '<path d="M20 50 Q 32 12 44 50 M25 38 H 39" fill="none" stroke="#d9b870" stroke-width="3" stroke-linecap="round"/>'),
    "facet_experience": ("#2a2416", '<path d="M18 18 H 46 L 32 50 Z" fill="none" stroke="#d9b870" stroke-width="3" stroke-linejoin="round"/>'),
    "facet_breath": ("#12201c", '<path d="M14 30 Q 22 20 30 30 T 46 30 M14 42 Q 22 32 30 42 T 46 42" fill="none" stroke="#8fd1bb" stroke-width="3" stroke-linecap="round"/>'),
    "facet_eye": ("#241414", '<path d="M20 14 Q 46 32 20 50 M20 14 V 50 M14 32 H 48" fill="none" stroke="#d98a7e" stroke-width="3" stroke-linecap="round"/>'),
    "facet_blood": ("#241414", '<path d="M32 12 C 38 22 44 28 44 36 A 12 12 0 0 1 20 36 C 20 28 26 22 32 12 Z" fill="#9e1b20" stroke="#e0555a" stroke-width="1.5"/>'),
    "facet_sip": ("#12201c", FLASK),
    "facet_sole": ("#141a22", '<path d="M14 42 L 50 26 M16 50 H 48" fill="none" stroke="#9cc0e0" stroke-width="3" stroke-linecap="round"/>'),
    "facet_grip": ("#141a22", '<path d="M22 50 V 18 M32 50 V 14 M42 50 V 20 M18 36 Q 32 26 46 36" fill="none" stroke="#9cc0e0" stroke-width="3" stroke-linecap="round"/>'),
}

# Серебряный кол (§6.1): гранёное острие, обмотка рукояти.
HOOK = ('<path d="M22 12 Q 22 8 26 8 Q 30 8 30 12 Q 30 16 26 16 Q 22 16 22 12 Z M30 20 Q 34 18 36 22 Q 38 26 34 28 Q 30 30 28 26 Q 26 22 30 20 Z" fill="none" stroke="#8f8c88" stroke-width="2.5"/>'
        '<path d="M34 30 L 36 40 Q 37 50 30 52 Q 22 54 20 46 L 26 44 Q 27 48 30 47 Q 33 46 32 40 Z" fill="#9a9690" stroke="#d8d4cc" stroke-width="1"/>'
        '<path d="M20 46 L 16 42 L 26 44 Z" fill="#9a9690"/>')
STAKE = ('<path d="M50 12 L 40 26 L 20 46 L 18 44 L 38 24 Z" fill="#cfd3d9" stroke="#f3f5f7" stroke-width="0.8"/>'
         '<path d="M50 12 L 38 24" stroke="#8d939b" stroke-width="1.2"/>'
         '<path d="M22 42 L 14 50" stroke="#5e4530" stroke-width="5" stroke-linecap="round"/>')
# Ключ от склепа и фонарь фонарщика (§8.13, катакомбы): тяжёлый железный ключ; фонарь с огоньком за стеклом.
CRYPT_KEY = ('<circle cx="22" cy="22" r="8" fill="none" stroke="#a49f96" stroke-width="3.5"/>'
             '<path d="M28 28 L 48 48 M40 40 L 44 36 M44 44 L 49 39" stroke="#a49f96" stroke-width="3.5" stroke-linecap="round"/>')
LANTERN = ('<path d="M26 12 Q 32 6 38 12" fill="none" stroke="#8f8c88" stroke-width="2.5"/>'
           '<rect x="22" y="16" width="20" height="4" fill="#4a4642"/><rect x="22" y="46" width="20" height="4" fill="#4a4642"/>'
           '<rect x="24" y="20" width="16" height="26" fill="#f0a64a" stroke="#4a4642" stroke-width="2.5"/>'
           '<path d="M32 26 Q 36 32 32 40 Q 28 32 32 26 Z" fill="#fff1c9"/>')
# Доспехи-болванки с сопротивлением огню (§8.6, лава Пекла): плащ, фартук с бляхами, капюшон; огонёк — защита от огня.
EMBER = '<path d="M50 40 Q 55 47 50 54 Q 45 47 50 40 Z" fill="#f08a3a" stroke="#ffd29a" stroke-width="0.8"/>'
FIRE_CLOAK = ('<path d="M24 12 Q 32 16 40 12 L 46 50 Q 32 54 18 50 Z" fill="#5a4636" stroke="#8a7058" stroke-width="2"/>'
              '<path d="M28 20 L 26 48 M36 20 L 38 48" stroke="#3e3026" stroke-width="2"/>' + EMBER)
SMITH_APRON = ('<path d="M24 12 H 40 V 20 L 46 24 V 52 H 18 V 24 L 24 20 Z" fill="#4a3424" stroke="#7a5a40" stroke-width="2"/>'
               '<circle cx="26" cy="32" r="2" fill="#a49f96"/><circle cx="38" cy="32" r="2" fill="#a49f96"/>'
               '<circle cx="26" cy="44" r="2" fill="#a49f96"/><circle cx="38" cy="44" r="2" fill="#a49f96"/>' + EMBER)
FELT_HOOD = ('<path d="M18 46 Q 16 16 32 12 Q 48 16 46 46 L 40 48 Q 40 30 32 28 Q 24 30 24 48 Z" fill="#5c5850" stroke="#8a857a" stroke-width="2"/>'
             + EMBER)
# Одежда и броня стартовых героев (§1.3, 2026-11-29): рубаха с безрукавкой, кожаная куртка с ремнями.
VILLAGE_CLOTHES = ('<path d="M20 16 L 28 12 Q 32 16 36 12 L 44 16 L 50 26 L 44 30 V 52 H 20 V 30 L 14 26 Z" fill="#8a8070" stroke="#b0a690" stroke-width="2"/>'
                   '<path d="M24 18 V 50 M40 18 V 50" stroke="#3a342c" stroke-width="5"/><path d="M20 40 H 44" stroke="#7a6040" stroke-width="2"/>')
VILLAGE_TROUSERS = ('<path d="M22 12 H 42 L 44 40 H 36 L 33 22 L 30 40 H 20 Z" fill="#6a5a46" stroke="#8a7a60" stroke-width="2"/>'
                    '<path d="M20 42 H 30 V 52 H 18 Z M34 42 H 44 L 46 52 H 34 Z" fill="#8a8070" stroke="#b0a690" stroke-width="1.5"/>'
                    '<path d="M20 46 H 30 M34 46 H 44" stroke="#5a5040" stroke-width="1.5"/>')
MILITIA_BRACERS = ('<path d="M18 14 L 30 14 L 32 40 L 30 52 H 20 L 16 40 Z" fill="#5a3e28" stroke="#8a6440" stroke-width="2"/>'
                   '<path d="M34 14 L 46 14 L 48 40 L 44 52 H 34 L 32 40 Z" fill="#5a3e28" stroke="#8a6440" stroke-width="2"/>'
                   '<path d="M21 20 L 27 24 M21 28 L 27 32 M37 20 L 43 24 M37 28 L 43 32" stroke="#c8b89a" stroke-width="1.5"/>')
MILITIA_BOOTS = ('<path d="M20 10 H 30 V 36 H 20 Z M34 10 H 44 V 36 H 34 Z" fill="#4a4038" stroke="#6a5e50" stroke-width="1.5"/>'
                 '<path d="M18 30 H 31 V 46 L 34 52 H 16 V 30 Z M33 30 H 46 V 52 H 30 L 33 46 Z" fill="#3e2a1a" stroke="#7a5638" stroke-width="2"/>')
KNIGHT_CUIRASS = ('<path d="M18 16 L 28 12 Q 32 16 36 12 L 46 16 L 50 30 L 44 32 V 52 H 20 V 32 L 14 30 Z" fill="#3a3632" stroke="#8a8478" stroke-width="2"/>'
                  '<path d="M24 22 H 40 V 34 Q 32 40 24 34 Z" fill="#7a7468" stroke="#b0aa9c" stroke-width="1.5"/>'
                  '<path d="M22 40 H 42 M22 46 H 42" stroke="#6a5038" stroke-width="3"/>')
MILITIA_LEATHER = ('<path d="M20 16 L 28 12 Q 32 18 36 12 L 44 16 L 48 28 L 44 30 V 52 H 20 V 30 L 16 28 Z" fill="#5a3e28" stroke="#8a6440" stroke-width="2"/>'
                   '<path d="M32 18 V 52" stroke="#2a1c12" stroke-width="2"/><path d="M20 30 H 44 M20 42 H 44" stroke="#2a1c12" stroke-width="3"/>'
                   '<circle cx="32" cy="30" r="2" fill="#a49f96"/><circle cx="32" cy="42" r="2" fill="#a49f96"/>')

ITEMS = {
    "stick": ("#1c1712", STICK), "sword": ("#141a20", SWORD), "candlestick": ("#17181b", HAMMER), "hammer": ("#1a1614", HAMMER),
    "shield_hoplon": ("#1c1712", SHIELD), "bow_hunter": ("#1c1712", BOW), "bow_guard": ("#161a1e", BOW),
    "has_bow": ("#1c1712", BOW), "flask": ("#1c1214", FLASK), "flask_vessel": ("#1c1214", FLASK),
    "flask_potency": ("#12201c", POTENCY), "tempered_glass": ("#141a22", GLASS), "clear_glass": ("#141a22", CLEAR),
    "facet_slot": ("#141a22", SLOT), "recipe_heavy_hammer": ("#1c1712", RECIPE), "chain_hook": ("#16181c", HOOK), "boss_smith_echo": ("#141a22", ECHO), "echoes": ("#141a22", ECHO),
    "note": ("#1c1712", NOTE), "mud": ("#2a1f14", MUD), "regen": ("#12201c", REGEN), "unknown": ("#141112", UNKNOWN),
    "arrow": ("#1c1712", ARROW), "fire_arrow": ("#24160e", FIRE_ARROW), "poison_arrow": ("#1e1224", POISON_ARROW), "tar_arrow": ("#141110", TAR_ARROW), "poison": ("#1e1224", POISONED),
    "cold": ("#101a22", COLD), "heat": ("#241a0c", HEAT), "warm": ("#24140c", WARM),
    "burning": ("#24140c", BURNING), "corroded": ("#16200c", CORRODED), "tar": ("#141110", TARRED),
    "staff": ("#141a22", STAFF), "greatsword": ("#141a20", GREATSWORD), "axe": ("#1c1712", AXE),
    "dagger": ("#141a20", DAGGER), "torch": ("#24140c", TORCH), "glint": ("#1a1a24", GLINT), "silver_stake": ("#161a20", STAKE),
    "crypt_key": ("#16181c", CRYPT_KEY), "lantern": ("#1c1712", LANTERN),
    "armor_fire_cloak": ("#1c1712", FIRE_CLOAK), "armor_smith_apron": ("#1c1712", SMITH_APRON), "armor_felt_hood": ("#16181c", FELT_HOOD),
    "armor_village_clothes": ("#1c1712", VILLAGE_CLOTHES), "armor_militia_leather": ("#1c1712", MILITIA_LEATHER),
    "armor_village_trousers": ("#1c1712", VILLAGE_TROUSERS), "armor_militia_bracers": ("#1c1712", MILITIA_BRACERS),
    "armor_militia_boots": ("#1c1712", MILITIA_BOOTS), "armor_knight_cuirass": ("#1c1712", KNIGHT_CUIRASS),
}

# Вкладки меню паузы и пустые ячейки снаряжения (§8.12, 2026-11-09): светлый контур на тёмном.
LINE = 'fill="none" stroke="#c9c3b8" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"'
DIM = 'fill="none" stroke="#6d6a66" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"'
MENU = {
    "menu_equipment": ("#16181c", f'<path d="M24 14 H 40 V 26 Q 40 40 32 48 Q 24 40 24 26 Z" {LINE}/><path d="M32 20 V 40 M27 28 H 37" {LINE}/>'),
    "menu_items": ("#16181c", f'<path d="M20 24 H 44 L 46 50 H 18 Z" {LINE}/><path d="M26 24 Q 26 14 32 14 Q 38 14 38 24" {LINE}/>'),
    "menu_status": ("#16181c", f'<circle cx="32" cy="20" r="6" {LINE}/><path d="M20 50 Q 20 32 32 30 Q 44 32 44 50" {LINE}/>'),
    "menu_settings": ("#16181c", f'<circle cx="32" cy="32" r="8" {LINE}/><path d="M32 12 V 18 M32 46 V 52 M12 32 H 18 M46 32 H 52 M18 18 L 22 22 M42 42 L 46 46 M46 18 L 42 22 M22 42 L 18 46" {LINE}/>'),
    "menu_map": ("#16181c", f'<path d="M14 18 L 26 14 L 38 18 L 50 14 V 46 L 38 50 L 26 46 L 14 50 Z" {LINE}/><path d="M26 14 V 46 M38 18 V 50" {LINE}/>'),
    "menu_exit": ("#16181c", f'<path d="M22 14 H 42 V 50 H 22" {LINE}/><path d="M34 32 H 14 M20 26 L 14 32 L 20 38" {LINE}/>'),
    "slot_head": ("#121315", f'<path d="M20 40 V 28 Q 20 14 32 14 Q 44 14 44 28 V 40 L 38 46 H 26 Z M26 30 H 38" {DIM}/>'),
    "slot_body": ("#121315", f'<path d="M20 16 L 26 14 Q 32 20 38 14 L 44 16 L 46 30 L 40 30 V 50 H 24 V 30 L 18 30 Z" {DIM}/>'),
    "slot_hands": ("#121315", f'<path d="M24 50 V 30 Q 24 26 27 26 V 16 M27 26 V 14 M32 26 V 12 M37 26 V 14 M40 50 V 26 Q 40 22 37 22" {DIM}/>'),
    "slot_legs": ("#121315", f'<path d="M22 14 H 42 L 40 50 H 34 L 32 28 L 30 50 H 24 Z" {DIM}/>'),
    "slot_ring": ("#121315", f'<circle cx="32" cy="38" r="12" {DIM}/><circle cx="32" cy="38" r="8" {DIM}/><path d="M27 22 L32 15 L37 22 Z" {DIM}/>'),
    "slot_shield": ("#121315", f'<circle cx="32" cy="32" r="16" {DIM}/>'),
    "slot_weapon": ("#121315", f'<path d="M44 16 L 24 40 M18 34 L 30 46 M24 40 L 17 49" {DIM}/>'),
    "slot_bow": ("#121315", f'<path d="M24 14 Q 48 32 24 50 V 14" {DIM}/>'),
    "slot_arrow": ("#121315", f'<path d="M16 48 L 46 18 M38 18 H 46 V 26" {DIM}/>'),
    "slot_item": ("#121315", f'<path d="M28 16 H 36 V 22 A 12 12 0 1 1 28 22 Z" {DIM}/>'),
    "slot_locked": ("#121315", f'<rect x="22" y="30" width="20" height="16" rx="2" {DIM}/><path d="M26 30 V 24 Q 26 18 32 18 Q 38 18 38 24 V 30" {DIM}/>'),
}

# Страница мастера в окне торговца (§8.12): кузнец — наковальня и молот, травница — ступка. Без рамки, цвет даёт вкладка.
WHITE = 'fill="none" stroke="#ffffff" stroke-width="3.4" stroke-linecap="round" stroke-linejoin="round"'
CRAFTS = {
    "craft_smith": f'<path d="M12 30 H 50 Q 49 38 39 39 L 37 45 H 44 V 52 H 20 V 45 H 27 L 25 39 Q 15 38 12 30 Z" {WHITE}/><path d="M24 12 H 38 V 20 H 24 Z M38 16 H 54" {WHITE}/>',
    "craft_herbs": f'<path d="M14 30 H 50 Q 49 46 39 49 V 53 H 25 V 49 Q 15 46 14 30 Z" {WHITE}/><path d="M32 30 L 46 9" {WHITE}/><path d="M24 24 Q 16 20 18 10 Q 27 12 26 24" {WHITE}/>',
}


def icon(fill, art):
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64">
<defs>{METAL}</defs>
<rect x="2" y="2" width="60" height="60" fill="#141112"/>
<rect x="5" y="5" width="54" height="54" fill="{fill}"/>
{art}
<rect x="2.5" y="2.5" width="59" height="59" fill="none" stroke="url(#m)" stroke-width="4"/>
<rect x="5.5" y="5.5" width="53" height="53" fill="none" stroke="#0a0908" stroke-width="1"/>
</svg>
"""


# Медальон зелья: кольцо с шипами, середина прозрачная — в ней лежит значок зелья.
MEDALLION = f"""<svg xmlns="http://www.w3.org/2000/svg" width="160" height="160" viewBox="0 0 160 160">
<defs>{METAL}<radialGradient id="w" cx="0.45" cy="0.4" r="0.7"><stop offset="0" stop-color="#1d1718"/><stop offset="1" stop-color="#050404"/></radialGradient></defs>
<circle cx="80" cy="80" r="56" fill="url(#w)"/>
<polygon points="80,2 90,30 80,40 70,30" fill="url(#m)" stroke="#a39d94" stroke-width="0.8"/>
<polygon points="80,158 90,130 80,120 70,130" fill="url(#m)" stroke="#a39d94" stroke-width="0.8"/>
<polygon points="2,80 30,70 40,80 30,90" fill="url(#m)" stroke="#a39d94" stroke-width="0.8"/>
<polygon points="158,80 130,70 120,80 130,90" fill="url(#m)" stroke="#a39d94" stroke-width="0.8"/>
<polygon points="22,22 40,30 44,40 34,36" fill="url(#m)"/><polygon points="138,22 120,30 116,40 126,36" fill="url(#m)"/>
<polygon points="22,138 40,130 44,120 34,124" fill="url(#m)"/><polygon points="138,138 120,130 116,120 126,124" fill="url(#m)"/>
<circle cx="80" cy="80" r="62" fill="none" stroke="url(#m)" stroke-width="12"/>
<circle cx="80" cy="80" r="69" fill="none" stroke="#9a948b" stroke-opacity="0.55" stroke-width="1"/>
<circle cx="80" cy="80" r="56" fill="none" stroke="#0a0908" stroke-width="2"/>
<path d="M22 54 l -7 -3 M24 108 l -7 4 M50 20 l -2 -7 M110 20 l 2 -7 M138 54 l 7 -3 M136 108 l 7 4" stroke="#8a847c" stroke-width="2" stroke-linecap="round"/>
</svg>
"""

BADGE = f"""<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="0 0 48 48">
<defs>{METAL}</defs><circle cx="24" cy="24" r="20" fill="#0b0a0a" stroke="url(#m)" stroke-width="4"/>
</svg>
"""

# Бутылка зелья в медальоне (по вырезке автора): круглая колба, пробка, бечёвка, красное.
FLASK_BIG = """<svg xmlns="http://www.w3.org/2000/svg" width="80" height="100" viewBox="0 0 80 100">
<defs><linearGradient id="l" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#c22a2e"/><stop offset="1" stop-color="#5a0709"/></linearGradient>
<radialGradient id="g" cx="0.35" cy="0.3" r="0.8"><stop offset="0" stop-color="#d9e4ea" stop-opacity="0.24"/><stop offset="1" stop-color="#7c8a93" stop-opacity="0.08"/></radialGradient></defs>
<rect x="30" y="4" width="20" height="16" rx="3" fill="#7a5638"/><path d="M32 9 H 48 M32 14 H 48" stroke="#4e3522" stroke-width="1"/>
<rect x="32" y="19" width="16" height="22" rx="2" fill="url(#g)" stroke="#c7d2d8" stroke-opacity="0.45" stroke-width="1"/>
<path d="M30 33 H 50" stroke="#6b5440" stroke-width="2.4"/><path d="M32 34 q -12 -2 -10 -12 M48 34 q 12 -2 10 -12" stroke="#6b5440" stroke-width="1.6" fill="none"/>
<path d="M12 64 q 7 -4 14 0 t 14 0 t 14 0 t 14 0 A 28 28 0 0 1 12 64 Z" fill="url(#l)"/>
<path d="M12 64 q 7 -4 14 0 t 14 0 t 14 0 t 14 0" stroke="#e25458" stroke-opacity="0.6" stroke-width="1.2" fill="none"/>
<circle cx="40" cy="66" r="28" fill="url(#g)" stroke="#c7d2d8" stroke-opacity="0.5" stroke-width="1.4"/>
<path d="M22 54 a 21 21 0 0 1 12 -12" stroke="#ffffff" stroke-opacity="0.5" stroke-width="3" stroke-linecap="round" fill="none"/>
<circle cx="55" cy="78" r="2.2" fill="#ffffff" fill-opacity="0.5"/>
</svg>
"""


def bar(width, height, tip):
    """Рама полосы: два рельса с шипами и наконечник копья; середина прозрачная."""
    y0, y1 = 4, height - 4
    mid = height / 2
    end = width - tip
    thorns = []
    for x in range(60, end - 20, 110):
        thorns.append(f'<path d="M{x} {y0} l 5 -4 l 5 4" fill="#3e3a36" stroke="#8a847c" stroke-width="0.8"/>')
        thorns.append(f'<path d="M{x + 50} {y1} l 5 4 l 5 -4" fill="#3e3a36" stroke="#8a847c" stroke-width="0.8"/>')
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}">
<defs>{METAL}{METAL_H}</defs>
<path d="M0 {y0} H {end} M0 {y1} H {end}" stroke="url(#mh)" stroke-width="5"/>
<path d="M0 {y0 + 2.5} H {end} M0 {y1 - 2.5} H {end}" stroke="#0a0908" stroke-width="1"/>
<path d="M2 {y0} V {y1}" stroke="url(#mh)" stroke-width="4"/>
{''.join(thorns)}
<polygon points="{end - 4},{y0 - 4} {end + 22},{mid} {end - 4},{y1 + 4} {end + 4},{mid}" fill="url(#m)" stroke="#9a948b" stroke-width="0.8"/>
<polygon points="{end + 18},{mid - 4} {width},{mid} {end + 18},{mid + 4}" fill="url(#m)"/>
</svg>
"""


# Рамка окна находки (§8.12, референс автора): узорные линии, завитки, ромб-эмблема со звездой.
POPUP = """<svg xmlns="http://www.w3.org/2000/svg" width="900" height="220" viewBox="0 0 900 220">
<defs><linearGradient id="b" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#050608" stop-opacity="0"/><stop offset="0.12" stop-color="#050608" stop-opacity="0.86"/><stop offset="0.88" stop-color="#050608" stop-opacity="0.86"/><stop offset="1" stop-color="#050608" stop-opacity="0"/></linearGradient>
<linearGradient id="e" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2a3038"/><stop offset="1" stop-color="#0c0f13"/></linearGradient></defs>
<rect x="40" y="46" width="820" height="128" fill="url(#b)"/>
<g fill="none" stroke="#a99d8c" stroke-linecap="round">
<path d="M70 46 H 410 M490 46 H 830 M70 174 H 830" stroke-width="1.6"/>
<path d="M120 52 H 780 M120 168 H 780" stroke-width="0.6" stroke-opacity="0.55"/>
<path d="M70 46 q -22 -14 -40 -2 q 14 2 20 12 M70 174 q -22 14 -40 2 q 14 -2 20 -12" stroke-width="1.4"/>
<path d="M830 46 q 22 -14 40 -2 q -14 2 -20 12 M830 174 q 22 14 40 2 q -14 -2 -20 -12" stroke-width="1.4"/>
<path d="M30 110 L 6 110 M30 110 l 18 -26 M30 110 l 18 26 M48 84 l -6 -12 M48 136 l -6 12" stroke-width="1.4"/>
<path d="M870 110 L 894 110 M870 110 l -18 -26 M870 110 l -18 26 M852 84 l 6 -12 M852 136 l 6 12" stroke-width="1.4"/>
<path d="M160 46 l -8 -9 M200 46 l 6 -8 M260 46 l -6 -10 M330 46 l 7 -8 M570 46 l -7 -8 M640 46 l 6 -10 M700 46 l -6 -8 M740 46 l 8 -9" stroke-width="1"/>
<path d="M180 174 l -7 9 M290 174 l 6 10 M380 174 l -6 8 M520 174 l 6 8 M610 174 l -6 10 M720 174 l 7 9" stroke-width="1"/>
<path d="M410 46 q 20 -6 40 -34 q 20 28 40 34" stroke-width="1.4"/>
</g>
<polygon points="450,4 480,36 450,68 420,36" fill="url(#e)" stroke="#a99d8c" stroke-width="1.6"/>
<polygon points="450,16 455,32 468,36 455,40 450,56 445,40 432,36 445,32" fill="#dbeeff"/>
<path d="M450 196 l 10 8 l -10 8 l -10 -8 z" fill="none" stroke="#a99d8c" stroke-width="1.2"/>
<path d="M330 204 H 436 M464 204 H 570" stroke="#a99d8c" stroke-width="0.8" stroke-opacity="0.6"/>
</svg>
"""

# Разделитель для меню осколка.
DIVIDER = """<svg xmlns="http://www.w3.org/2000/svg" width="440" height="16" viewBox="0 0 440 16">
<path d="M0 8 H 206 M234 8 H 440" stroke="#a99d8c" stroke-width="1"/><path d="M220 1 l 7 7 l -7 7 l -7 -7 z" fill="none" stroke="#a99d8c" stroke-width="1.2"/>
</svg>
"""

# Ромб-маркер выбранного пункта меню и точка мастерства.
MARK = """<svg xmlns="http://www.w3.org/2000/svg" width="16" height="22" viewBox="0 0 16 22"><polygon points="8,1 15,11 8,21 1,11" fill="#c9b99c"/></svg>
"""
MARK_EMPTY = """<svg xmlns="http://www.w3.org/2000/svg" width="16" height="22" viewBox="0 0 16 22"><polygon points="8,1.5 14.5,11 8,20.5 1.5,11" fill="none" stroke="#c9b99c" stroke-opacity="0.6" stroke-width="1.4"/></svg>
"""


def button(top, bottom, border, border_alpha):
    """Плашка кнопки в рамке (как «Подтвердить» в макете): вертикальный градиент, тонкая рамка
    и едва заметный блик по верхнему краю. Тянется девятью частями (StyleBoxTexture, поля 3 px)."""
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64">
<defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{top}"/><stop offset="1" stop-color="{bottom}"/></linearGradient></defs>
<rect x="0.5" y="0.5" width="63" height="63" fill="url(#g)" stroke="{border}" stroke-opacity="{border_alpha}" stroke-width="1"/>
<path d="M2 2 H 62" stroke="#ffffff" stroke-opacity="0.06" stroke-width="1"/>
</svg>
"""


# Плашка заголовка раздела (как «Характеристики» и «Статус игрока» в Dark Souls): тёмный металл
# с отливом слева, светлая кромка сверху, тёмная снизу, тонкая рамка, ромб у левого края.
SECTION = """<svg xmlns="http://www.w3.org/2000/svg" width="96" height="40" viewBox="0 0 96 40">
<defs><linearGradient id="h" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#3a4250"/><stop offset="0.35" stop-color="#232830"/><stop offset="1" stop-color="#14171c"/></linearGradient>
<linearGradient id="v" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffffff" stop-opacity="0.10"/><stop offset="0.5" stop-color="#ffffff" stop-opacity="0"/><stop offset="1" stop-color="#000000" stop-opacity="0.35"/></linearGradient></defs>
<rect x="0.5" y="0.5" width="95" height="39" fill="url(#h)" stroke="#5e5a54" stroke-width="1"/>
<rect x="1" y="1" width="94" height="38" fill="url(#v)"/>
<path d="M1 1.5 H 95" stroke="#a39d94" stroke-opacity="0.7" stroke-width="1"/>
<path d="M1 38.5 H 95" stroke="#000000" stroke-opacity="0.6" stroke-width="1"/>
<path d="M10 14 l 6 6 l -6 6 l -6 -6 z" fill="#c9b99c" fill-opacity="0.85"/>
</svg>
"""


# Знак добивания над врагом (§6.1): клинок остриём вниз в багровом ореоле, капля крови.
FINISHER_MARK = """<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64">
<defs><radialGradient id="g"><stop offset="0" stop-color="#c0262c" stop-opacity="0.75"/><stop offset="1" stop-color="#c0262c" stop-opacity="0"/></radialGradient></defs>
<circle cx="32" cy="32" r="30" fill="url(#g)"/>
<path d="M32 58 L 27 40 V 18 H 37 V 40 Z" fill="#e8ebef" stroke="#1a0c0c" stroke-width="1.6" stroke-linejoin="round"/>
<path d="M32 56 V 20" stroke="#9aa1aa" stroke-width="1.2"/>
<rect x="19" y="13" width="26" height="5" rx="2" fill="#b8892f" stroke="#1a0c0c" stroke-width="1.4"/>
<rect x="29.5" y="4" width="5" height="9" rx="1.5" fill="#5e4530" stroke="#1a0c0c" stroke-width="1.2"/>
<path d="M44 44 C 46 48 48 50 48 52 A 4 4 0 0 1 40 52 C 40 50 42 48 44 44 Z" fill="#b3161c" stroke="#1a0c0c" stroke-width="1.2"/>
</svg>
"""

def main():
    ICONS.mkdir(parents=True, exist_ok=True)
    HUD.mkdir(parents=True, exist_ok=True)
    for name, (fill, art) in {**ITEMS, **FACETS, **MENU}.items():
        (ICONS / f"{name}.svg").write_text(icon(fill, art), encoding="utf-8")
    for name, art in {**CONSUMABLES, **CRAFTS}.items():
        (ICONS / f"{name}.svg").write_text(loose(art), encoding="utf-8")
    files = {"medallion": MEDALLION, "badge": BADGE, "flask": FLASK_BIG, "bar_long": bar(620, 34, 70),
             "bar_short": bar(470, 26, 54), "popup_frame": POPUP, "divider": DIVIDER, "mark": MARK, "mark_empty": MARK_EMPTY,
             "button": button("#1f2329", "#0c0e11", "#8f8a82", 0.9),
             "button_lit": button("#2a2f37", "#12151a", "#e6eaee", 1.0),
             "button_off": button("#15181c", "#0a0b0d", "#8f8a82", 0.35),
             "section": SECTION, "finisher_mark": FINISHER_MARK}
    for name, text in files.items():
        (HUD / f"{name}.svg").write_text(text, encoding="utf-8")
    print("icons:", len(ITEMS) + len(FACETS) + len(MENU) + len(CONSUMABLES) + len(CRAFTS), "hud:", len(files))


if __name__ == "__main__":
    main()
