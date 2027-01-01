# Страница «Модели»

Все модели игры по локациям: крутить, смотреть ночной свет и сетку, отметить «Нравится» или «Переделать», оставить заметку (автор, 2027-01-01).
Страница — личный артефакт claude.ai «Модели Осколков»; отметки лежат в её базе, коллекция `marks`, документ — id модели (`verdict`, `note`).

1. `python -X utf8 tools/gallery/build_gallery.py` — список `models.json`: что где стоит, берётся из самих комнат; имена, порядок и «новые» — в скрипте. Новая модель без имени — ошибка.
2. `"$MS_BLENDER" -b --factory-startup --python tools/gallery/export_previews.py -- <папка> <i> 4` для i = 0…3 сразу — лёгкие копии (15–30 тыс. граней, WebP) и снимки; готовые пропускает.
3. `<python ComfyUI> -I -X utf8 tools/gallery/pack.py <папка>` — `index.html`, `models.json`, `thumbs.webp`.
4. Публикация — `index.html`, `models.json`, `thumbs.webp`, `herbalist_rig.mp4`, `m/*.glb`; за раз не больше 64 МБ.

Папка — `$MS_AI_ROOT/gallery`, в git её нет.
