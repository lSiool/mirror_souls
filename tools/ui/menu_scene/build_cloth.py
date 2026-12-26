#!/usr/bin/env python3
"""Плащ героя и знамя для фона главного меню (§8.12): симуляция ткани заранее, в игре — только текстура с кадрами.

    python tools/ui/menu_scene/build_cloth.py        нужен numpy; из корня проекта

Точки ткани (сетка cols × rows) связаны нитями и диагоналями, на них дуют порывы ветра, тело — капсулы по костям
(bones.json, пишет build_menu_scene.gd с аргументом bones). Последние кадры плавно переходят в первые: ход по кругу.
Файл .cloth: int32 кадров, cols, rows, затем half-float RGBA — место точки в сцене, строка на кадр; кадров 15 в секунду
(капюшон — 3), между ними шейдер ведёт кривую. В игру их кладёт build_menu_scene.gd (bake).
"""
import json
import os
import struct

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
FPS, LOOP, BLEND, WARM = 30, 300, 60, 90
SUB, ITER = 5, 11
G = np.array([0.0, -9.8, 0.0])
rng = np.random.default_rng(3)


def gust(t, p, base, power, seed):
    """Ветер в точке: ровный поток, порывы и мелкая рябь, бегущая по ткани."""
    along = p @ np.array([-1.7, 0.6, 0.8])
    slow = 0.62 + 0.26 * np.sin(t * 0.83 + seed) + 0.18 * np.sin(t * 1.71 + seed * 2.1) + 0.10 * np.sin(t * 3.3 + seed)
    ripple = 0.42 * np.sin(along * 5.2 - t * 7.5 + seed) + 0.25 * np.sin(along * 11.0 - t * 13.0 + p[:, 1] * 5.0)
    w = np.outer(slow * (1.0 + 0.35 * ripple), base)
    w[:, 2] += power * 0.42 * np.sin(along * 4.3 - t * 6.1 + seed * 0.7) * slow
    w[:, 1] += power * 0.16 * np.sin(along * 6.0 - t * 8.0)
    return w


def links(cols, rows, rest, start, sewn):
    """Нити: соседи, диагонали, через одного (жёсткость на сгиб). Группами без общих точек — можно считать разом."""
    idx = np.arange(cols * rows).reshape(rows, cols)
    groups = []
    for dj, di, hard in [(0, 1, 1.0), (1, 0, 1.0), (1, 1, 0.45), (1, -1, 0.45), (0, 2, 0.10), (2, 0, 0.10)]:
        for part in range(4):
            a, b = [], []
            for j in range(rows - dj):
                for i in range(max(0, -di), cols - max(0, di)):
                    key = ((i // di) % 2 if dj == 0 else (j // dj) % 2) + 2 * (((i // 2) % 2) if (di and dj) else 0)
                    if key == part:
                        a.append(idx[j, i]); b.append(idx[j + dj, i + di])
            if a:
                a, b = np.array(a), np.array(b)
                length = np.linalg.norm(rest[a] - rest[b], axis=1)
                # у ворота ткань скроена по плечам: длина нитей — как лежит
                lies = np.linalg.norm(start[a] - start[b], axis=1)
                groups.append((a, b, np.where(a < sewn * cols, lies, length), hard))
    return groups


def push_out(p, capsules):
    for a, b, r in capsules:
        ab = b - a
        t = np.clip(((p - a) @ ab) / max(ab @ ab, 1e-9), 0.0, 1.0)
        d = p - (a + t[:, None] * ab)
        dist = np.linalg.norm(d, axis=1)
        deep = dist < r
        if deep.any():
            p[deep] += d[deep] / np.maximum(dist[deep], 1e-6)[:, None] * (r - dist[deep])[:, None]


def save(name, frames, cols, rows):
    data = np.ones((len(frames), cols * rows, 4), np.float16)
    data[:, :, :3] = frames
    with open(os.path.join(HERE, name + ".cloth"), "wb") as out:
        out.write(struct.pack("<iii", len(frames), cols, rows)); out.write(data.tobytes())


def simulate(name, start, rest, cols, rows, pinned, wind, power, drag, capsules, floor=None, seed=1.0, sewn=0):
    p, old = start.copy(), start.copy()
    groups = links(cols, rows, rest, start, sewn)
    free = np.ones(len(p)); free[pinned] = 0.0
    dt = 1.0 / FPS / SUB
    idx = np.arange(cols * rows).reshape(rows, cols)
    frames = []
    for f in range(WARM + LOOP + BLEND):
        for s in range(SUB):
            t = (f + s / SUB) / FPS
            grid = p.reshape(rows, cols, 3)
            n = np.cross(np.gradient(grid, axis=1), np.gradient(grid, axis=0)).reshape(-1, 3)
            n /= np.maximum(np.linalg.norm(n, axis=1), 1e-9)[:, None]
            v = (p - old) / dt
            flow = gust(t, p, wind, power, seed) - v
            push = n * np.einsum("ij,ij->i", flow, n)[:, None] * drag + flow * drag * 0.06
            new = p + (p - old) * 0.992 + (G + push) * dt * dt
            old = p
            p = np.where(free[:, None] > 0, new, start)
            for _ in range(ITER):
                for a, b, length, hard in groups:
                    d = p[b] - p[a]
                    dist = np.maximum(np.linalg.norm(d, axis=1), 1e-9)
                    wa, wb = free[a], free[b]
                    k = hard * (dist - length) / dist / np.maximum(wa + wb, 1e-9)
                    p[a] += d * (k * wa)[:, None]
                    p[b] -= d * (k * wb)[:, None]
                push_out(p, capsules)
                if floor is not None:
                    p[:, 1] = np.maximum(p[:, 1], floor)
                p[pinned] = start[pinned]
        if f >= WARM:
            frames.append(p.copy())
    frames = np.array(frames)
    # петля: хвост вплавлен в начало
    k = (np.arange(BLEND) / BLEND)[:, None, None]
    k = k * k * (3 - 2 * k)
    frames[:BLEND] = frames[LOOP:LOOP + BLEND] * (1 - k) + frames[:BLEND] * k
    frames = frames[:LOOP]
    a, b, long, _ = [np.concatenate(k) for k in zip(*[(g[0], g[1], g[2], np.zeros(len(g[0]))) for g in groups if g[3] == 1.0])]
    stretch = np.percentile(np.linalg.norm(frames[:, a] - frames[:, b], axis=2) / long, 99.9)
    save(name, frames[::2], cols, rows)
    print("%s: %d кадров, %d точек, растяжение до %.2f, x %.2f…%.2f, y %.2f…%.2f, скачок кадра %.3f м" % (
        name, LOOP, cols * rows, stretch, frames[..., 0].min(), frames[..., 0].max(), frames[..., 1].min(), frames[..., 1].max(),
        np.linalg.norm(np.roll(frames, -1, 0) - frames, axis=2).max()))


def cloak():
    with open(os.path.join(HERE, "bones.json"), encoding="utf-8") as file:
        b = {k: np.array(v) for k, v in json.load(file).items()}
    cols, rows, length = 48, 48, 1.40
    neck = b["Neck"]
    right = b["RightUpperArm"] - b["LeftUpperArm"]; right[1] = 0; right /= np.linalg.norm(right)
    back = np.cross(np.array([0.0, 1.0, 0.0]), right)
    if back[2] < 0:                                   # спина — к камере (+Z)
        back = -back
    start, rest = np.zeros((rows, cols, 3)), np.zeros((rows, cols, 3))
    for i in range(cols):
        s = i / (cols - 1) * 2 - 1                    # −1 левое плечо спереди … +1 правое
        a = s * 2.05
        fold = 0.014 * np.sin(i * 1.55)
        for j in range(rows):
            v = j / (rows - 1)
            over = min(v / 0.17, 1.0)                 # от ворота через плечи, дальше вниз
            rx = 0.085 + (0.250 - 0.085) * np.sin(over * np.pi / 2) + 0.13 * v
            rz = 0.085 + (0.180 - 0.085) * np.sin(over * np.pi / 2) + 0.20 * v
            y = neck[1] + 0.035 - 0.10 * over ** 2 - max(v - 0.17, 0) * length * 1.05
            r = 1 + fold * 6 * v
            start[j, i] = neck * [1, 0, 1] + right * np.sin(a) * rx * r + back * (np.cos(a) * rz * r - 0.015) + [0, y, 0]
            width = 0.30 + 0.80 * min(over, 1) + 1.15 * v
            rest[j, i] = [s * width / 2 * 1.12, -(v * length), 0]
    start, rest = start.reshape(-1, 3), rest.reshape(-1, 3)
    def cap(a, c, r): return (b[a], b[c], r)
    up = np.array([0, 0.05, 0])
    capsules = [cap("Hips", "Chest", 0.165), (b["Chest"], b["UpperChest"] + up, 0.165), cap("LeftUpperArm", "RightUpperArm", 0.105), (b["UpperChest"], neck, 0.09),
                cap("LeftUpperArm", "LeftLowerArm", 0.108), cap("RightUpperArm", "RightLowerArm", 0.108), cap("LeftLowerArm", "LeftHand", 0.075), cap("RightLowerArm", "RightHand", 0.075),
                cap("LeftUpperLeg", "LeftLowerLeg", 0.125), cap("RightUpperLeg", "RightLowerLeg", 0.125), cap("LeftLowerLeg", "LeftFoot", 0.085), cap("RightLowerLeg", "RightFoot", 0.085),
                (b["Hips"] - [0, 0.12, 0], b["Hips"], 0.225), (b["LeftUpperLeg"] - [0.05, 0.33, 0], b["RightUpperLeg"] + [0.05, -0.33, 0], 0.225)]
    pinned = np.concatenate([np.arange(cols), np.arange(cols) + cols, np.arange(cols) + 2 * cols])
    simulate("cloak", start, rest, cols, rows, pinned, np.array([-3.5, 0.15, 0.5]), 3.2, 2.2, capsules, floor=0.03, seed=0.4, sewn=11)


def banner():
    cols, rows, width, length = 30, 58, 0.98, 1.62
    base = np.array([2.98, 0.0, 0.35])
    # перекладина повёрнута к камере (BANNER_TURN в build_menu_scene.gd): ветер дует в полотно, а не вдоль
    along = np.array([-np.cos(0.5), 0.0, np.sin(0.5)])
    s, v = np.meshgrid(np.linspace(0, 1, cols), np.linspace(0, 1, rows))
    start = base + [0, 2.98, 0] + (0.075 + s * width)[:, :, None] * along - (v * length)[:, :, None] * np.array([0, 1.0, 0]) + 0.02 * np.sin(s * 26)[:, :, None] * np.array([0.5, 0, 0.88])
    rest = np.dstack([s * width, -v * length, 0 * s])
    pole = [(base + [0, -0.3, 0], base + [0, 3.4, 0], 0.045)]
    simulate("banner", start.reshape(-1, 3), rest.reshape(-1, 3), cols, rows, np.arange(cols), np.array([-3.9, 0.5, -0.4]), 7.5, 2.7, pole, seed=2.3)


def hood():
    """Капюшон с оплечьем: форма готовая, ветер только шевелит — голова под ним не гнётся."""
    with open(os.path.join(HERE, "bones.json"), encoding="utf-8") as file:
        b = {k: np.array(v) for k, v in json.load(file).items()}
    cols, rows = 48, 44
    right = b["RightUpperArm"] - b["LeftUpperArm"]; right[1] = 0; right /= np.linalg.norm(right)
    back = np.cross(np.array([0.0, 1.0, 0.0]), right)
    back = -back if back[2] < 0 else back
    head = b["Head"] + [0, 0.115, 0]
    chest = (b["LeftUpperArm"] + b["RightUpperArm"]) / 2
    chest[[0, 2]] = 0.5 * chest[[0, 2]] + 0.5 * b["Neck"][[0, 2]]
    # полоса за полосой сверху вниз: v, полуширина, полуглубина, высота, сдвиг назад
    keys = np.array([[0.0, 0.004, 0.004, head[1] + 0.150, 0.045], [0.08, 0.066, 0.085, head[1] + 0.146, 0.045], [0.20, 0.120, 0.150, head[1] + 0.080, 0.040], [0.33, 0.143, 0.172, head[1] - 0.025, 0.034],
                     [0.45, 0.146, 0.165, head[1] - 0.120, 0.026], [0.53, 0.158, 0.162, head[1] - 0.180, 0.016], [0.62, 0.205, 0.176, head[1] - 0.225, 0.006], [0.76, 0.262, 0.196, head[1] - 0.285, 0.004],
                     [0.88, 0.292, 0.216, head[1] - 0.375, 0.004], [1.0, 0.305, 0.232, head[1] - 0.480, 0.004]])
    v = np.linspace(0, 1, rows)
    w, d, y, shift = [np.interp(v, keys[:, 0], keys[:, k]) for k in range(1, 5)]
    for _ in range(3):                                  # сгладить изломы ключей
        for line in (w, d, y, shift):
            line[1:-1] = 0.25 * line[:-2] + 0.5 * line[1:-1] + 0.25 * line[2:]
    a = np.linspace(-np.pi, np.pi, cols)
    base = np.zeros((rows, cols, 3)); out = np.zeros((rows, cols, 3))
    for j in range(rows):
        mix = np.clip((v[j] - 0.45) / 0.2, 0, 1)
        mid = head * (1 - mix) + chest * mix
        for i in range(cols):
            side = right * np.sin(a[i]) + back * np.cos(a[i])
            folds = 1 + 0.055 * np.sin(a[i] * 9 + 0.8 + 2.0 * v[j]) * np.clip((v[j] - 0.42) * 3, 0, 1) + 0.03 * np.sin(a[i] * 3 + v[j] * 9)
            folds += 0.05 * np.exp(-((v[j] - 0.50 - 0.03 * np.sin(a[i] * 2)) / 0.035) ** 2) - 0.04 * np.exp(-((v[j] - 0.44 - 0.03 * np.sin(a[i] * 2 + 1)) / 0.03) ** 2)
            peak = 0.075 * np.exp(-((v[j] - 0.13) / 0.08) ** 2) * max(np.cos(a[i]), 0) ** 3   # острый задок
            base[j, i] = [mid[0], y[j], mid[2]] + right * np.sin(a[i]) * w[j] * folds + back * (np.cos(a[i]) * d[j] * folds + shift[j] + peak)
            out[j, i] = side
    frames = np.zeros((LOOP, rows, cols, 3))
    for f in range(LOOP):
        t = 2 * np.pi * f / LOOP
        wave = 0.006 * np.sin(5 * t + a[None, :] * 2 + v[:, None] * 6) + 0.004 * np.sin(9 * t - v[:, None] * 11 + a[None, :])
        loose = np.clip((v - 0.60) / 0.4, 0, 1)[:, None] + 0.25
        frames[f] = base + out * (wave * loose)[:, :, None] + np.array([-0.012, 0.0, 0.0]) * (loose * (0.5 + 0.5 * np.sin(3 * t)))[:, :, None]
    save("hood", frames[::10].reshape(LOOP // 10, -1, 3), cols, rows)
    print("hood: %d точек" % (cols * rows))


if __name__ == "__main__":
    import sys
    from concurrent.futures import ProcessPoolExecutor
    with ProcessPoolExecutor(3) as pool:
        for job in [pool.submit(cloak), pool.submit(banner), pool.submit(hood)]:
            job.result()
