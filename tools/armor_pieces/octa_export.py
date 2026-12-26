import bpy, sys
from mathutils import Vector
a=sys.argv[sys.argv.index("--")+1:]
tex, out = a
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath="/tmp/dl2/Octaminator_0/Octaminator_lowpoly_final.fbx")
src=[o for o in bpy.context.scene.objects if o.type=='MESH'][0]
for m in src.modifiers: m.show_viewport = m.type!='ARMATURE'
bpy.context.view_layer.update(); dg=bpy.context.evaluated_depsgraph_get()
me=bpy.data.meshes.new_from_object(src.evaluated_get(dg)); me.transform(src.matrix_world)
o=bpy.data.objects.new("octa",me); bpy.context.scene.collection.objects.link(o)
for x in list(bpy.data.objects):
    if x is not o: bpy.data.objects.remove(x,do_unlink=True)
vs=[v.co for v in me.vertices]
mn=Vector(map(min,*[(v.x,v.y,v.z) for v in vs])) if False else Vector((min(v.x for v in vs),min(v.y for v in vs),min(v.z for v in vs)))
mx=Vector((max(v.x for v in vs),max(v.y for v in vs),max(v.z for v in vs)))
print("bounds",mn,mx)
s=2.0/(mx.z-mn.z)
for v in me.vertices: v.co=Vector(((v.co.x-(mn.x+mx.x)/2)*s,(v.co.y-(mn.y+mx.y)/2)*s,(v.co.z-mn.z)*s))
img=bpy.data.images.load(tex)
m=bpy.data.materials.new("m"); m.use_nodes=True
t=m.node_tree.nodes.new("ShaderNodeTexImage"); t.image=img
m.node_tree.links.new(t.outputs[0], m.node_tree.nodes["Principled BSDF"].inputs[0])
me.materials.clear(); me.materials.append(m)
print("tris", sum(len(p.vertices)-2 for p in me.polygons))
bpy.ops.export_scene.gltf(filepath=out,export_format='GLB')
