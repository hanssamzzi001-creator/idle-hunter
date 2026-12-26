# Export the CC0 OpenGameArt "Knight (rigged mid poly)" armour as pknight.glb (see tools/armor_art/README.md).
# Run: python -I pknight_export.py out.glb  (pip install bpy; edit the .blend path below)
import bpy,sys,bmesh
from mathutils import Vector
bpy.ops.wm.open_mainfile(filepath="/tmp/dl/knight/knight.blend")
KEEP=["Helmet","BreastPlate","Shoulder-Plate","Gauntlets","cuisse","Shoes","Belt"]
# palette: 0 silver, 1 gold, 2 black, 3 chain/other
img=bpy.data.images.new("pal",4,8)
cols=[(0.66,0.67,0.69,1),(0.77,0.60,0.27,1),(0.09,0.09,0.10,1),(0.45,0.45,0.47,1)]
px=[]
for r in range(8):
    for c in cols: px+=list(c)
img.pixels=px
img.filepath_raw="/tmp/bs/pal.png"; img.file_format='PNG'; img.save()
mat=bpy.data.materials.new("pk"); mat.use_nodes=True
nt=mat.node_tree; bs=nt.nodes["Principled BSDF"]; tx=nt.nodes.new("ShaderNodeTexImage"); tx.image=img; tx.interpolation='Closest'
nt.links.new(tx.outputs[0],bs.inputs["Base Color"]); bs.inputs["Roughness"].default_value=0.5
cell={"White":0,"SilverGlossy":0,"Gold":1,"Black]":2}
objs=[]
deps=bpy.context.evaluated_depsgraph_get()
for n in KEEP:
    o=bpy.data.objects[n]
    for m in o.modifiers:
        if m.type in ('ARMATURE','BUILD'): m.show_viewport=False
    bpy.context.view_layer.update()
    deps=bpy.context.evaluated_depsgraph_get()
    ev=o.evaluated_get(deps)
    me=bpy.data.meshes.new_from_object(ev)
    me.transform(o.matrix_world)
    names=[m.name if m else "" for m in o.data.materials]
    while len(me.uv_layers): me.uv_layers.remove(me.uv_layers[0])
    me.uv_layers.new(name='UVMap')
    bm=bmesh.new(); bm.from_mesh(me)
    uv=bm.loops.layers.uv.verify()
    for f in bm.faces:
        nm=names[f.material_index] if f.material_index<len(names) else ""
        c=cell.get(nm,3)
        for l in f.loops: l[uv].uv=((c+0.5)/4,1.0-(KEEP.index(n)+0.5)/8)
        f.material_index=0
    bm.to_mesh(me); bm.free()
    me.materials.clear(); me.materials.append(mat)
    if n in ("Shoulder-Plate","BreastPlate"):
        tmp=bpy.data.objects.new("tmp",me); bpy.context.scene.collection.objects.link(tmp)
        md=tmp.modifiers.new("d","DECIMATE"); md.ratio=0.15 if n=="Shoulder-Plate" else 0.6
        bpy.context.view_layer.update(); dg=bpy.context.evaluated_depsgraph_get()
        me=bpy.data.meshes.new_from_object(tmp.evaluated_get(dg)); bpy.data.objects.remove(tmp,do_unlink=True)
    no=bpy.data.objects.new(n+"_x",me); bpy.context.scene.collection.objects.link(no); objs.append(no)
    print(n,len(me.polygons))
# delete everything else
for o in list(bpy.data.objects):
    if o not in objs: bpy.data.objects.remove(o,do_unlink=True)
mn=Vector((1e9,)*3); mx=Vector((-1e9,)*3)
for o in objs:
    for v in o.data.vertices:
        mn=Vector(map(min,mn,v.co)); mx=Vector(map(max,mx,v.co))
print("bounds",mn,mx)
s=2.0/(mx.z-mn.z)
for o in objs:
    for v in o.data.vertices:
        v.co=Vector((-(v.co.x-(mn.x+mx.x)/2)*s,-(v.co.y-(mn.y+mx.y)/2)*s,(v.co.z-mn.z)*s))
bpy.ops.object.select_all(action='DESELECT')
for o in objs: o.select_set(True)
bpy.context.view_layer.objects.active=objs[0]
bpy.ops.object.join()
bpy.ops.export_scene.gltf(filepath=sys.argv[-1],export_format='GLB',use_selection=False,export_apply=False)
for o in []:
    xs=[v.co for v in o.data.vertices]
    print("B",o.name, [round(min(c[i] for c in xs),3) for i in range(3)], [round(max(c[i] for c in xs),3) for i in range(3)])
