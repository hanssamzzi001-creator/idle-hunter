import bpy,sys
from mathutils import Vector
bpy.ops.wm.open_mainfile(filepath="/tmp/dl/sf/x/Sci-fi Soldiers 2/Mesh.blend")
skin=sys.argv[-2]
img=bpy.data.images.load(skin if skin.startswith("/") else f"/tmp/dl/sf/x/Sci-fi Soldiers 2/{skin}_Albedo.tga")
img.scale(1024,1024)
mat=bpy.data.materials.new("sf"); mat.use_nodes=True
nt=mat.node_tree; bs=nt.nodes["Principled BSDF"]; tx=nt.nodes.new("ShaderNodeTexImage"); tx.image=img
nt.links.new(tx.outputs[0],bs.inputs["Base Color"])
objs=[]
for n in ["Body","Head3","HandSimple"]:
    o=bpy.data.objects[n]
    for m in o.modifiers: m.show_viewport = m.type!='ARMATURE'
    bpy.context.view_layer.update(); dg=bpy.context.evaluated_depsgraph_get()
    me=bpy.data.meshes.new_from_object(o.evaluated_get(dg)); me.transform(o.matrix_world)
    me.materials.clear(); me.materials.append(mat)
    no=bpy.data.objects.new(n+"_x",me); bpy.context.scene.collection.objects.link(no); objs.append(no)
    print(n, len(me.polygons), [round(x,2) for x in o.matrix_world.translation])
for o in list(bpy.data.objects):
    if o not in objs: bpy.data.objects.remove(o,do_unlink=True)
mn=Vector((1e9,)*3); mx=Vector((-1e9,)*3)
for o in objs:
    for v in o.data.vertices: mn=Vector(map(min,mn,v.co)); mx=Vector(map(max,mx,v.co))
print("bounds",mn,mx)
s=2.0/(mx.z-mn.z); sg=float(sys.argv[-3])
for o in objs:
    for v in o.data.vertices: v.co=Vector((sg*(v.co.x-(mn.x+mx.x)/2)*s,sg*(v.co.y-(mn.y+mx.y)/2)*s,(v.co.z-mn.z)*s))
bpy.ops.object.select_all(action='DESELECT')
for o in objs: o.select_set(True)
bpy.context.view_layer.objects.active=objs[0]; bpy.ops.object.join()
bpy.ops.export_scene.gltf(filepath=sys.argv[-1],export_format='GLB',export_image_format='JPEG')
