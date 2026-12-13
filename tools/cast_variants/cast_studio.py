"""Blender-only presentation file. Open at the finished pose. Scrub back to sculpt."""
import bpy
import sys
from pathlib import Path
from math import tau
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
LIB = ROOT/'art_source'/'cast_variants'/'mochi'
sys.path.insert(0,str(ROOT/'tools'/'cast_variants'))
from sculpt_take import animate_sculpt


def camera_pose(cam, frame, center, span, yaw=0):
    cam.location = Vector(center)+Vector((yaw,-10,.68))
    cam.rotation_euler = (Vector(center)-cam.location).to_track_quat('-Z','Y').to_euler()
    cam.data.ortho_scale = span
    cam.keyframe_insert(data_path='location',frame=frame)
    cam.keyframe_insert(data_path='rotation_euler',frame=frame)
    cam.data.keyframe_insert(data_path='ortho_scale',frame=frame)


def studio():
    s = bpy.context.scene
    s.name = "Trenchcoop | Cast"
    bpy.context.preferences.filepaths.save_version=0
    bpy.context.preferences.filepaths.file_preview_type='NONE'
    for ob in list(s.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    for coll in list(s.collection.children):
        s.collection.children.unlink(coll)
    s.frame_start,s.frame_end=1,456
    s.render.fps=24
    s.render.resolution_x,s.render.resolution_y=1440,1000
    s.render.resolution_percentage=100
    s.render.engine='BLENDER_WORKBENCH'
    s.render.image_settings.file_format='PNG'
    s.view_settings.view_transform='Standard'
    s.world.color=(.055,.044,.094)
    s.render.film_transparent=False
    pieces=[]
    for role,x,sc,title in [('trio',-1.08,1,'01   Visitors'),('clerk',1.446,1.38,'02   Shopkeeper')]:
        group=bpy.data.collections.new(title)
        s.collection.children.link(group)
        with bpy.data.libraries.load(str(LIB/(role+'.blend')),link=False) as (src, dest):
            dest.objects = src.objects
        for ob in dest.objects:
            group.objects.link(ob)
            if not ob.parent:
                ob.location.x+=x
                ob.scale*=sc
            pieces.append(ob)
    bpy.context.view_layer.update()
    for ob in pieces:
        ob.hide_set(False)
        ob.hide_render=False
    for child in bpy.data.objects['clerk_Gasp'].children_recursive:
        child.hide_set(True)
        child.hide_render=True
    subjects={k:bpy.data.objects[k] for k in ['Captain','Picker','Scout','clerk_Head']}
    animate_sculpt(pieces,subjects)
    cam=bpy.data.objects.new("Closeups",bpy.data.cameras.new("Cast lens"))
    s.collection.objects.link(cam)
    s.camera=cam
    cam.data.type='ORTHO'
    cam.data.passepartout_alpha=1.
    for tag,fr in [('BLOCK',1),('NURI',49),('MOA',97),('DURI',145),('OWNER',193),
                   ('PAINT',241),('CAST',289),('SHOULDERS',322),('BACK',379),('COAT',441)]:
        s.timeline_markers.new(tag,frame=fr)
    full=(0,0,1.634)
    for first,last,center,span,yaw in [
        (1,39,full,5.52,-.6), (50,91,(-1.09,-.24,2.688),2.25,-1.25),
        (101,139,(-1.03,-.57,1.75),1.69,1.18), (149,187,(-1.12,-.56,.86),1.72,-1.14),
        (197,230,(1.4,-.31,2.37),2.64,1.68),(241,313,full,5.52,0)]:
        camera_pose(cam,first,center,span,yaw)
        camera_pose(cam,last,center,span,-yaw)
    camera_pose(cam,331,full,5.52)
    camera_pose(cam,424,full,5.52)
    camera_pose(cam,445,full,5.52)
    # Use matching straight segments for the three camera axes so that
    # consecutive close-ups stay locked on each face at every intermediate frame.
    for datablock in (cam,cam.data):
        for layer in datablock.animation_data.action.layers:
            for strip in layer.strips:
                for bag in strip.channelbags:
                    for curve in bag.fcurves:
                        for point in curve.keyframe_points:
                            point.interpolation='LINEAR'
    visitor=bpy.data.objects["Trio"]
    for f,angle in [(313,0),(326,-.26),(379,-tau/2),(433,-tau),(456,-tau)]:
        visitor.rotation_euler.z=angle
        visitor.keyframe_insert(data_path="rotation_euler",frame=f)
    for name in ("Overcoat","Carry","Wave","Fedora"):
        for ob in bpy.data.objects[name].children_recursive:
            if ob.type != 'MESH':
                continue
            for f,hide in [(1,False),(322,True),(441,False)]:
                ob.hide_viewport=ob.hide_render=hide
                for attr in ('hide_render','hide_viewport'):
                    ob.keyframe_insert(data_path=attr, frame=f)
    for area in bpy.context.screen.areas:
        if area.type != 'VIEW_3D':
            continue
        space=area.spaces.active
        space.overlay.show_overlays=False
        space.region_3d.view_perspective='CAMERA'
        space.region_3d.view_camera_zoom=10
        space.shading.type='SOLID'
        space.shading.background_type='WORLD'
        space.show_region_ui=False
        paint(space.shading)
    paint(s.display.shading)
    s.frame_set(313)
    bpy.context.view_layer.update()
    bpy.ops.wm.save_as_mainfile(filepath=str(LIB/'Cast.blend'),compress=True)
    print('CAST',len(pieces),'parts',len(bpy.data.shape_keys),'shape stacks')
    return s


def paint(settings):
    settings.light='STUDIO'
    settings.studio_light='paint.sl'
    settings.color_type='MATERIAL'
    settings.show_specular_highlight=False
    settings.show_cavity=True
    settings.cavity_type='WORLD'
    settings.curvature_ridge_factor=.5
    settings.curvature_valley_factor=.8
    settings.show_object_outline=True
    settings.object_outline_color=(.028,.012,.046)


if __name__ == '__main__':
    studio()
