"""Bind the production sculpt, save a portable posing master and light a lookbook."""
from pathlib import Path
import bpy, sys
from mathutils import Vector

HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[1]
sys.path.insert(0,str(HERE))
from cast_rig import rig_trio

SOURCE=ROOT/'art_source'/'cast_variants'/'mochi'
OUT=ROOT/'builds'/'characters'
OUT.mkdir(parents=True,exist_ok=True)


def aim(ob,point=(0,0,1.67)):
    ob.rotation_euler=(Vector(point)-ob.location).to_track_quat('-Z','Y').to_euler()


def studio(s):
    stage=bpy.data.collections.new('Studio | render only')
    s.collection.children.link(stage)
    def create(name,data,pos):
        ob=bpy.data.objects.new(name,data)
        ob.location=pos
        stage.objects.link(ob)
        ob.hide_set(True)
        aim(ob)
        return ob
    s.camera=create("Portrait",bpy.data.cameras.new("Portrait"),(2.2,-11,2.78))
    s.camera.data.type='ORTHO'
    s.camera.data.ortho_scale=3.96
    for name,pos,size,power,color in [
        ('Butter key',(-3.25,-4.3,6.2),3.9,545,(1.,.82,.67)),
        ('Window',(4,-2,3.9),3.75,320,(.54,.74,1.)),
        ('Pearl edge',(-1.5,2.6,4.3),2.1,615,(.66,1.,1.)),
        ('Velvet',(0,-3.5,.62),2.,64,(1.,.61,.52))]:
        light=bpy.data.lights.new(name,'AREA')
        light.energy=power
        light.shape='DISK'
        light.size=size
        light.color=color
        create(name,light,pos)
    s.world=bpy.data.worlds.new("Midnight sky")
    s.world.color=(.21,.18,.34)
    m=bpy.data.meshes.new('Cove')
    path=[(-8,-.005),(2,-.005),(2.8,.04),(3.32,.25),(3.72,.7),(4.,1.22),(4.2,2.2),(4.24,12)]
    m.from_pydata([(x,y,z) for y,z in path for x in (-12,12)],[],
                   [(i,i+1,i+3,i+2) for i in range(0,2*len(path)-2,2)])
    for p in m.polygons:p.use_smooth=True
    floor=create('Seamless backdrop',m,(0,0,0))
    floor.rotation_euler=(0,0,0)
    mat=bpy.data.materials.new("Astral lavender")
    mat.diffuse_color=(.095,.067,.169,1.)
    mat.roughness=.88
    surface=mat.node_tree.nodes["Principled BSDF"]
    surface.inputs['Base Color'].default_value=mat.diffuse_color
    surface.inputs['Roughness'].default_value=.88
    floor.data.materials.append(mat)
    s.render.engine='CYCLES'
    s.view_settings.view_transform='AgX'
    s.view_settings.look='AgX - Medium High Contrast'
    s.view_settings.exposure=-.16
    s.cycles.samples=30
    s.cycles.max_bounces=5
    s.cycles.use_denoising=True
    s.render.resolution_x=1260
    s.render.resolution_y=1640
    s.render.resolution_percentage=100
    s.render.image_settings.file_format='PNG'


def gpu(s):
    prefs=bpy.context.preferences.addons["cycles"].preferences
    for driver in ['OPTIX','CUDA']:
        try:
            prefs.compute_device_type=driver
            prefs.get_devices()
            if any(d.type==driver for d in prefs.devices):
                for d in prefs.devices:d.use=d.type==driver
                s.cycles.device='GPU'
                break
        except (TypeError,RuntimeError):
            pass


def run():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE/'trio.blend'))
    bpy.context.preferences.filepaths.save_version=0
    s=bpy.context.scene
    arm=rig_trio(list(s.objects),s)
    studio(s)
    s.render.filepath='//renders/Portrait_'
    bpy.context.view_layer.objects.active=arm
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE/'TrioRig.blend'),compress=True)
    gpu(s)
    def shot(name):
        s.render.filepath=str(OUT/(name+'.png'))
        bpy.ops.render.render(write_still=True)
    if '--draft' in sys.argv:
        s.render.resolution_percentage=50
        s.cycles.samples=8
    shot('Trio')
    for part in ['Wave','Carry','Overcoat','Fedora']:
        for ob in s.objects[part].children_recursive: ob.hide_render=True
    s.camera.location=(-2.1,-11,2.43)
    aim(s.camera)
    shot('Undercoat')
    s.camera.location=(2.4,-11,2.43)
    aim(s.camera,(0,0,1.78))
    s.camera.data.ortho_scale=4.21
    s.frame_set(55)
    shot('Jump')
    s.camera.location=(-4.5,10,2.74)
    aim(s.camera)
    s.frame_set(1)
    shot('Back')

if __name__=='__main__':
    run()
