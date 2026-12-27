"""Closed trench and a smiling human disguise for the walk to checkout.

Run after the mochi trio. The exported pivots are shared with the open coat.
"""
import sys
from pathlib import Path
from math import sin,cos,tau,pi
import bpy

HERE = Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
TARGET = HERE.parents[1]/'art_source'/'cast_variants'/'mochi'
DEST = HERE.parents[1]/'assets'/'models'/'disguise.glb'


def close_coat(coat):
    from tailor import _CUT,_lined,_panel,_cord,_tube,_stud
    # The underlap follows the same cutting pattern as the two front pieces.
    rows=[]
    for z,w,d,width,fold in _CUT:
        a=(width+.087)/w
        rows.append([(sin(t)*w,-cos(t)*(d-.027)-.009*sin(8*t+z),z+.016*(z<.15))
                     for t in [a*(i/8-1) for i in range(17)]])
    _lined(_panel(coat,"Underlap",rows,"cloth",wrap=False),.048,.009,"hem")
    hem=[[ (x,y-.009,z) for x,y,z in row ] for row in rows[:3]]
    _lined(_panel(coat,"Facing",hem,"hem",wrap=False),.018,.005)
    _cord(coat,"Front seam",[row[7] for row in rows[1:15]],.008,"hem")
    # A small shadow under the lapels hints at the line of sight from within.
    slit=[]
    for z,y,w in [(1.282,-.449,.085),(1.296,-.455,.128),
                  (1.34,-.456,.128),(1.358,-.456,.103)]:
        slit.append([(x,y+.007*abs(x)/w,z) for x in (-w,-w*.5,0,w*.5,w)])
    _lined(_panel(coat,"Peep slit",slit,"inner",wrap=False),.04,.005)
    _cord(coat,"Slit welt",slit[-1],.017,"hem")
    for z,w,d in [(1.103,.055,.431),(.749,.053,.458),(.511,.052,.468)]:
        _stud(coat,.012,-d,z,w,"belt",.019)
        _stud(coat,.012,-d-.015,z,w*.57,"brass",.012)
    # A cream dress shirt tucked between the lapels.
    shirt=[]
    for z,w,y in [(1.464,.021,-.46),(1.696,.188,-.463),
                  (1.812,.204,-.43),(1.954,.157,-.306)]:
        shirt.append([(t*w,y+.062*t*t,z) for t in (-1,-.5,0,.5,1)])
    _lined(_panel(coat,"Dinner shirt",shirt,"canvas",wrap=False),.071,.012)
    for s in (-1,1):
        _tube(coat,"Bow",[(s*.019,-.473,1.737,.034,.034),
              (s*.081,-.479,1.756,.053,.062),(s*.158,-.463,1.772,.075,.082),
              (s*.185,-.453,1.773,.047,.064)],"cherry",14)
    _stud(coat,0,-.526,1.75,.069,"cherry",.038)
    _stud(coat,0,-.557,1.75,.031,"gold",.014)
    _tube(coat,"Neck",[(0,0,1.77,.214),(0,-.021,1.957,.217),
                        (0,-.041,2.1,.221)],"blossom",24)
    for s in (-1,1):
        _tube(coat,"Trouser",[(s*.355,-.05,.066,.123),
              (s*.355,-.05,.164,.155),(s*.332,-.009,.393,.178)],"inner",16)


def millinery(captain):
    from parts import pivot
    from mochi import star
    from tailor import _panel,_tube,_stud
    hat=pivot("Fedora",(.023,-.012,.292),captain)
    hat.rotation_euler.y=-.17
    hat.rotation_euler.x=-.105

    def mill(name,mat,profile,bend=0):
        rows=[]
        for z,w,d in profile:
            rows.append([(w*sin(a),-d*cos(a),z+bend*(sin(a)**2-.23*cos(a)))
                         for a in [tau*i/40 for i in range(40)]])
        _panel(hat,name,rows,mat)
    mill("Bound brim","hem",[(.046,.491,.456),(.048,.588,.51),
         (.066,.617,.538),(.079,.617,.539),(.09,.594,.521)],.042)
    mill("Wool brim","cloth",[(.076,.606,.532),(.09,.614,.535),
         (.112,.584,.509),(.119,.499,.473)],.042)
    mill("Pinched crown","cloth",[(.087,.462,.439),(.112,.473,.443),
         (.244,.446,.397),(.304,.414,.357),(.326,.355,.31),(.328,.287,.253),
         (.302,.221,.195),(.273,.163,.142),(.26,.091,.084)])
    mill("Petersham","belt",[(.13,.476,.444),(.144,.484,.448),
         (.225,.464,.418),(.236,.459,.415)])
    mill("Gold border","lapel",[(.217,.467,.422),(.228,.465,.42)])
    _stud(hat,.218,-.386,.187,.078,"ink",.035)
    star(hat,.218,-.427,.191,.069,.16)
    _tube(hat,"Feather",[(-.25,-.342,.168,.017),(-.331,-.293,.246,.044),
          (-.407,-.209,.352,.037),(-.469,-.167,.388,.007)],"lapel",12)


def face(captain):
    from tailor import _panel,_tube,_lined
    from parts import pivot,ball
    rows=[]
    for z,w,d,y in [(-.483,.121,.102,-.077),(-.457,.238,.206,-.058),
                    (-.408,.326,.262,-.062),(-.342,.396,.331,-.055),
                    (-.239,.468,.382,-.041),(-.144,.5,.407,-.029),
                    (-.061,.507,.423,-.013),(.054,.502,.431,0),
                    (.153,.496,.414,.019),(.267,.45,.35,.033),
                    (.349,.358,.285,.046),(.408,.216,.189,.06),(.429,.093,.079,.068)]:
        rows.append([(w*sin(a),y-d*cos(a),z) for a in [tau*i/44 for i in range(44)]])
    _panel(captain,"Face",rows,"blossom")
    # A coiffed hairline with a deep nape, short sideburns and side part.
    rows=[]
    for t in [0,.047,.139,.265,.416,.58,.78,.9,.988]:
        row=[]
        for j in range(48):
            a=tau*j/48
            b0=.089+.565*cos(a)+.061*sin(4*a)-.071*sin(2*a)
            b=b0*(1-t)+pi*.5*t
            row.append((.565*cos(b)*sin(a),.042-.476*cos(b)*cos(a),.507*sin(b)))
        rows.append(row)
    _lined(_panel(captain,"Pomade",rows,"hair",ends=False),.09,.005)
    _tube(captain,"Forelock",[(-.436,-.181,.179,.066),(-.376,-.274,.229,.082),
            (-.269,-.355,.261,.088),(-.112,-.377,.292,.091),(.05,-.367,.337,.067),
            (.159,-.298,.379,.027)],"hair",16)
    _tube(captain,"Light in the hair",[(-.388,-.327,.244,.009),
            (-.267,-.44,.27,.018),(-.133,-.463,.304,.011),
            (-.072,-.443,.329,.005)],"umber",9)
    eyes=pivot("CaptainEyes",(0,0,-.055332),captain)
    for s in (-1,1):
        x=s*.514
        ball(captain,"Ear",(x,.014,-.066),(.112,.094,.142),"blossom",-.219*s,seg=18)
        ball(captain,"Ear hollow",(x+s*.025,-.062,-.055),(.059,.028,.083),"gill",-.204*s,seg=16)
        ball(captain,"Tragus",(x+s*.013,-.091,-.086),(.031,.016,.043),"blossom",seg=12)
        _tube(captain,"Sideburn",[(s*.431,-.174,-.088,.031),
            (s*.47,-.164,-.021,.054),(s*.463,-.157,.12,.079),
            (s*.4,-.154,.237,.083)],"hair",14)
        # Small curls at the back soften the cut underneath the hat.
        for k in range(3):
            a=s*(1.848+.49*k)
            w=.498-.067*k/2
            ball(captain,"Nape curl",(w*sin(a),.053-.394*cos(a),-.057-.05*k),
                 (.101,.079,.111),"hair",seg=14)
        # Whites and the pupil are separate pieces under the blink pivot.
        x=s*.208
        eye=ball(eyes,"Sclera",(x,-.378,.039),(.126,.073,.135),"snow",-.056*s,seg=24)
        eye.rotation_euler.z=s*.348
        iris=ball(eyes,"Iris",(x-.02*s,-.435,.034),(.084,.027,.102),"hair",seg=22)
        iris.rotation_euler.z=.179*s
        ball(eyes,"Pupil",(x-.026*s,-.457,.039),(.063,.017,.083),"void",seg=20)
        ball(eyes,"Catchlight",(x-.026*s-.027,-.469,.082),(.026,.01,.03),"snow",seg=12)
        ball(eyes,"Reflection",(x-.026*s+.029,-.47,.011),(.013,.009,.013),"honey",seg=10)
        d=.039 if s>0 else 0
        _tube(captain,"Brow",[(s*.113,-.404+.7*d,.14+d,.018),
                  (s*.157,-.406+.55*d,.172+d,.031),(s*.237,-.365+.6*d,.185+d,.033),
                  (s*.303,-.315+.64*d,.171+d,.023),(s*.342,-.277+.72*d,.137+d,.008)],"hair",12)
        cheek=ball(captain,"Rouge",(s*.349,-.307,-.143),(.094,.024,.052),"rouge",seg=18)
        cheek.rotation_euler.z=s*.62
        for u,v in ((-.039,.005),(.014,.017),(.034,-.009)):
            ball(captain,"Freckle",(s*(.349+u),-.334+.77*u,-.143+v),
                    (.012,.011,.012),"gill",seg=9)
    # Broad button nose sitting above a pair of waxed handlebar curls.
    ball(captain,"Nose",(0,-.466,-.099),(.152,.127,.117),"coral",seg=28)
    ball(captain,"Nose highlight",(-.052,-.579,-.061),(.039,.015,.018),"blossom",seg=14)
    for s in (-1,1):
        _tube(captain,"Handlebar",[(s*.007,-.462,-.203,.046),
              (s*.056,-.484,-.188,.073),(s*.118,-.463,-.184,.075),
              (s*.196,-.437,-.215,.058),(s*.258,-.403,-.227,.044),
              (s*.313,-.376,-.212,.031),(s*.354,-.344,-.167,.013),
              (s*.356,-.334,-.144,.004)],"hair",16)
        _tube(captain,"Wax curl",[(s*.067,-.557,-.18,.004),
               (s*.119,-.537,-.18,.011),(s*.155,-.508,-.201,.007),
               (s*.197,-.49,-.206,.003)],"umber",8)
    ball(captain,"Smile",(0,-.414,-.29),(.129,.029,.069),"lip",seg=22)
    _tube(captain,"Teeth",[(-.111,-.423,-.265,.008),(-.061,-.439,-.28,.019),
               (0,-.445,-.283,.019),(.061,-.439,-.28,.019),
               (.111,-.423,-.265,.008)],"snow",12)
    ball(captain,"Tongue",(0,-.435,-.332),(.055,.008,.016),"rouge",seg=14)


def model():
    import mochi
    from parts import pivot,palette
    import tailor
    palette(dict(blossom="ffb576",gill="c9584a",rouge="fb8062",coral="f68153",
                 hair="402033",umber="853d39",lip="6d2037",void="1e1029",
                 spruce="227364",milk="fff4cd",ink="261837",snow="fffdf3",
                 melon="ff6659",bluebell="82adff",denim="5267d5",star="ffdc47",
                 apricot="ff9b2e",cloth="df803a",lapel="ffbb60",hem="a9442c",
                 belt="6c2c33",inner="371e34",cherry="e33e49"))
    root=pivot("Trio",(0,0,0))
    coat=pivot("Coat",(0,0,.25),root)
    garment=pivot("Overcoat",(0,0,0),coat)
    tailor.outfit(garment)
    close_coat(garment)
    tailor.sleeves(coat)
    # The hidden stack still provides the same pivot chain and world heights.
    scout=pivot("ScoutBody",(0,0,-.25),coat)
    picker=pivot("PickerBody",(0,0,.71),scout)
    captain_body=pivot("CaptainBody",(0,0,.79),picker)
    captain=pivot("Captain",(-.012,-.104,1.109),captain_body)
    tailor.sneakers(scout)
    face(captain)
    millinery(captain)


def finish(scene):
    # Re-use the trio tiles, including the same normal-map encoding and UVs.
    import surface_pbr
    def read_tile(folder,kind):
        images=[]
        for suffix in ('normal','metalrough'):
            path=folder/(kind+'_'+suffix+'.png')
            img=bpy.data.images.load(str(path))
            img.colorspace_settings.name='Non-Color'
            img.pack()
            images.append(img)
        return tuple(images)
    write_tile=surface_pbr._tile
    try:
        surface_pbr._tile=read_tile
        surface_pbr.dress(scene,TARGET)
    finally:
        surface_pbr._tile=write_tile
    bpy.ops.object.select_all(action='DESELECT')
    bpy.ops.wm.save_as_mainfile(filepath=str(TARGET/'Disguise.blend'),compress=True)
    from runtime_opt import decimate_subpart, batch_joint_materials
    batch_cache={}
    for joint in [ob for ob in scene.objects if ob.type=='EMPTY']:
        parts=[ob for ob in joint.children if ob.type=='MESH']
        if not parts:
            continue
        bpy.ops.object.select_all(action='DESELECT')
        for part in parts:
            part.select_set(True)
        bpy.context.view_layer.objects.active=parts[0]
        bpy.ops.object.convert(target='MESH')
        for part in parts:
            decimate_subpart(part,180)
        bpy.ops.object.select_all(action='DESELECT')
        for part in parts:
            part.select_set(True)
        bpy.context.view_layer.objects.active=parts[0]
        if len(parts)>1:
            bpy.ops.object.join()
        ob=bpy.context.object
        ob.name=joint.name+'_mesh'
        bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
        batch_joint_materials(ob,joint.name,batch_cache,textured=True)
        tri=ob.modifiers.new('Runtime triangles','TRIANGULATE')
        tri.min_vertices=5
    assert 'FINISHED' in bpy.ops.export_scene.gltf(filepath=str(DEST),export_format='GLB',
          export_yup=True,export_animations=False,export_tangents=True,
          export_vertex_color='ACTIVE',export_apply=True)


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version=0
    bpy.context.preferences.filepaths.file_preview_type='NONE'
    model()
    bpy.context.view_layer.update()
    scene=bpy.context.scene
    scene.unit_settings.system='METRIC'
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type=='VIEW_3D':
                view=area.spaces.active
                view.shading.type='SOLID'
                view.shading.light='STUDIO'
                view.shading.studio_light='paint.sl'
                view.shading.color_type='MATERIAL'
                view.region_3d.view_location=(0,0,1.626)
                view.region_3d.view_distance=5.14
                view.region_3d.view_rotation=(.75,.65,.1,.12)
                view.overlay.show_overlays=False
    finish(scene)


if __name__=='__main__':
    build()
