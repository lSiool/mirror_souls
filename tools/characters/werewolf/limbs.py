"""Дотянуть руку или ногу до точки двумя костями — общее для arm_points.py и join.py."""
import bpy
from mathutils import Matrix


def reach(up, mid, end, goal, toward=None, keep=True):
    """end встаёт в goal; локоть или колено — в сторону toward (или где было); keep — кисть или стопа не поворачивается вслед. Возвращает, сколько не хватило."""
    update = bpy.context.view_layer.update
    was = end.matrix.to_quaternion()
    a, c = (mid.bone.head_local - up.bone.head_local).length, (end.bone.head_local - mid.bone.head_local).length
    top = up.matrix.translation.copy()
    way = goal - top
    r = min(max(way.length, abs(a - c) + 0.02), (a + c) * 0.985)
    way.normalize()
    bend = (toward if toward is not None else mid.matrix.translation) - top
    bend = (bend - way * bend.dot(way)).normalized()
    x = (a * a - c * c + r * r) / (2 * r)
    joint, tip_at = top + way * x + bend * max(a * a - x * x, 0) ** 0.5, top + way * r
    for b, tip, to in ((up, mid, joint), (mid, end, tip_at)):
        m = b.matrix.copy()
        turn = (tip.matrix.translation - m.translation).rotation_difference(to - m.translation)
        b.matrix = Matrix.LocRotScale(m.translation, turn @ m.to_quaternion(), m.to_scale())
        update()
    if keep:
        end.matrix = Matrix.LocRotScale(end.matrix.translation, was, end.matrix.to_scale())
        update()
    return (goal - tip_at).length
