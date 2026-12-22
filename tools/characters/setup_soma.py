"""Клипы мокапа GEM-X (скелет SOMA Native77, RGB MoCap) на манекене героя, 2026-11-21: карта костей и импорт.

SOMA называет кости по-своему: бедро — Leg, голень — Shin, грудь — Spine1/Spine2/Chest, шея — Neck1/Neck2.
При импорте Godot переименовывает их в гуманоидный профиль — клип ложится на манекен и своих персонажей.
Поза покоя SOMA — не T-поза, поэтому fix_silhouette.

Клипы — в assets/characters/anims/mocap/ (не в git). Выгрузка из RGB MoCap — FBX (tools/characters/mocap_video.py, см. docs/ANIMATION_PIPELINE.md).
Запуск из корня проекта: импорт → python tools/characters/setup_soma.py → импорт ещё раз.
"""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CLIPS = ROOT / "assets" / "characters" / "anims" / "mocap"
BONE_MAP = ROOT / "assets" / "characters" / "mannequin" / "soma_bone_map.tres"

BODY = {"Hips": "Hips", "Spine": "Spine1", "Chest": "Spine2", "UpperChest": "Chest", "Neck": "Neck1", "Head": "Head",
        "Jaw": "Jaw", "LeftEye": "LeftEye", "RightEye": "RightEye"}
LIMBS = {"Shoulder": "Shoulder", "UpperArm": "Arm", "LowerArm": "ForeArm", "Hand": "Hand",
         "UpperLeg": "Leg", "LowerLeg": "Shin", "Foot": "Foot", "Toes": "ToeBase"}
FINGERS = {
    "ThumbMetacarpal": "HandThumb1", "ThumbProximal": "HandThumb2", "ThumbDistal": "HandThumb3",
    "IndexProximal": "HandIndex2", "IndexIntermediate": "HandIndex3", "IndexDistal": "HandIndex4",
    "MiddleProximal": "HandMiddle2", "MiddleIntermediate": "HandMiddle3", "MiddleDistal": "HandMiddle4",
    "RingProximal": "HandRing2", "RingIntermediate": "HandRing3", "RingDistal": "HandRing4",
    "LittleProximal": "HandPinky2", "LittleIntermediate": "HandPinky3", "LittleDistal": "HandPinky4",
}


def bone_map() -> dict[str, str]:
    bones = dict(BODY)
    for side in ("Left", "Right"):
        for part, soma in {**LIMBS, **FINGERS}.items():
            bones[side + part] = side + soma
    return bones


def write_bone_map() -> None:
    lines = ['[gd_resource type="BoneMap" load_steps=2 format=3]', "",
             '[sub_resource type="SkeletonProfileHumanoid" id="SkeletonProfileHumanoid_1"]', "",
             "[resource]", 'profile = SubResource("SkeletonProfileHumanoid_1")']
    lines += [f'bone_map/{profile} = &"{bone}"' for profile, bone in bone_map().items()]
    BONE_MAP.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")


def patch_import(path: Path, skeleton_path: str) -> None:
    text = path.read_text(encoding="utf-8")
    sub = ('_subresources={\n"nodes": {\n"PATH:%s": {\n'
           '"retarget/bone_map": Resource("res://assets/characters/mannequin/soma_bone_map.tres"),\n'
           '"retarget/rest_fixer/fix_silhouette/enable": true\n}\n}\n}' % skeleton_path)
    start = text.index("_subresources=")
    end = text.index("\nfbx/", start) if "\nfbx/" in text[start:] else text.index("\ngltf/", start)
    text = text[:start] + sub + text[end:]
    text = text.replace("animation/trimming=true", "animation/trimming=false")
    path.write_text(text, encoding="utf-8", newline="\n")


if __name__ == "__main__":
    import sys
    write_bone_map()
    skeleton = sys.argv[1] if len(sys.argv) > 1 else "Skeleton3D"
    imports = sorted(CLIPS.glob("*.fbx.import"))
    for item in imports:
        patch_import(item, skeleton)
    print("ok:", BONE_MAP.relative_to(ROOT), "+", len(imports), "clips, skeleton node", skeleton)
