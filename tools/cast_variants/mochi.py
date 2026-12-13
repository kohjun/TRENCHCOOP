"""The three runaways. Heights in metres. Faces point to Blender -Y."""
from math import sin, cos, tau, pi
import bpy
from parts import pivot, ball, pill, shell, palette, finish
from patchwork import cut
from superette import bean, stroke

def build_clerk():
    from market_owner import build_clerk as owner
    return owner()


def star(p, x, y, z, r, angle=-.24):
    points = []
    for i in range(10):
        a = angle + pi*.2*i
        radius = r if i % 2 == 0 else r*.53
        points.append((x + radius*sin(a), y, z + radius*cos(a)))
    cut(p, "Enamel star", points, "star", r*.26, r*.089)


from face_mesh import grey


def antenna(head, side, tone, bulb, low=False):
    s=side
    if low:
        points=[(.251*s,0,.146,.028),(.358*s,.014,.236,.022),(.477*s,.001,.249,.017)]
        radius=.057
    else:
        points=[(.372*s,-.016,.26,.045),(.51*s,.028,.481,.034),(.658*s,.011,.62,.026)]
        radius=.089
    stroke(head,"Antenna",tone,points)
    x,y,z=points[-1][:3]
    ball(head,"Beacon",(x,y,z),(radius,)*3,bulb)
    dx,dy,dz=(x-points[-2][0],y-points[-2][1],z-points[-2][2])
    length=(dx*dx+dy*dy+dz*dz)**.5
    for distance,width,color in [(.93,.532,"brass"),(1.16,.43,"ink")]:
        center=[a-b*distance*radius/length for a,b in zip((x,y,z),(dx,dy,dz))]
        p,q=[[a+sign*b*.095*radius/length for a,b in zip(center,(dx,dy,dz))] for sign in (-1,1)]
        pill(head,"Beacon seat",p,q,width*radius,color)
    ball(head,"Signal glint",(x-radius*.32,y-radius*.827,z+radius*.35),
         (radius*.245,radius*.124,radius*.234),"snow",seg=12)


def nuri(body):
    head = grey(body,"Captain","Nuri",(-.012,-.104,1.109),(.537,.422,.477),"mint",.355,.625)
    for s in (-1,1):
        antenna(head,s,"mint","star")
    # Keep a sliver of disguise. The hat is too small for that big forehead.
    hat = pivot("Fedora",(.023,-.012,.471),head)
    hat.rotation_euler.y = -.17
    hat.rotation_euler.x = -.105
    bean(hat,"Brim",(0,0,-.016),(.445,.421,.045),"hem",.74)
    bean(hat,"Turned edge",(0,-.003,.001),(.448,.422,.04),"cloth",.73)
    shell(hat,"Crushed felt",[(.007,.318,.30),(.114,.291,.277),(.205,.254,.244),
          (.228,.226,.214),(.232,.194,.207),(.211,.159,.178),(.186,.001,.001)],"cloth")
    shell(hat,"Velvet band",[(.028,.321,.301),(.042,.319,.297),(.118,.3,.283),(.126,.29,.277)],"belt")
    ball(hat,"Pin backing",(.157,-.242,.094),(.074,.038,.07),"ink")
    star(hat,.157,-.281,.096,.066,.21)
    pill(hat,"Felt shine",(-.196,-.181,.186),(-.139,-.219,.19),.012,"lapel")
    return head


def moa(body):
    head = grey(body,"Picker","Moa",(.049,-.464,.947),(.356,.272,.306),"pink",.257,.55)
    stroke(head,"Antenna","pink",[(0,0,.275,.031),(.044,0,.376,.023),(.146,-.021,.441,.018)])
    ball(head,"Satellite",(.147,-.021,.448),(.069,.067,.069),"blossom")
    ball(head,"Satellite glint",(.128,-.081,.471),(.013,.012,.013),"snow",seg=12)
    # One orbit around the antenna tip.
    bpy.ops.mesh.primitive_torus_add(major_segments=32,minor_segments=8,
        major_radius=.1,minor_radius=.014,location=(.147,-.023,.448),rotation=(.25,-.33,0))
    finish(bpy.context.object,"Orbit ring","gill",head)
    ball(head,"Moon",(.232,-.047,.468),(.022,)*3,"star",seg=16)
    return head


def duri(body):
    head = grey(body,"Scout","Duri",(-.044,-.459,.837),(.328,.25,.29),"bluebell",.36,.69)
    for s in (-1,1):
        antenna(head,s,"bluebell","ice",True)
    # The little navigator's third eye stays open during blinks.
    ball(head,"Navigator eye",(0,-.232,.103),(.064,.035,.074),"void")
    ball(head,"Pin light",(-.017,-.265,.123),(.018,.006,.018),"snow",seg=12)
    return head


from tailor import outfit, sneakers, sleeves


def build_trio():
    palette(dict(mint="73edb5", void="171026", rouge="ff8190", spruce="227364", milk="fff4cd",
            iris_nuri="150e30",iris_moa="1e0c2a",iris_duri="0e1035",coral="ff596d",
            aura_nuri="92fff1",aura_moa="ffe7a3",aura_duri="82f4ff",
            ink="261837", iris="493a75", ice="96f5fb", snow="fffdf3", melon="ff6659",
            pink="ff99bd", gill="ec5079", blossom="fff2ea", bluebell="82adff", denim="5267d5",
            star="ffdc47", apricot="ff9b2e", cloth="df803a", lapel="ffbb60", hem="a9442c",
            belt="6c2c33", inner="371e34", cherry="e33e49"))
    root = pivot("Trio",(0,0,0))
    coat = pivot("Coat",(0,0,.25),root)
    outfit(pivot("Overcoat",(0,0,0),coat))
    sleeves(coat)
    from tower import stack
    scout,picker,captain = stack(coat)
    sneakers(scout)
    nuri(captain)
    moa(picker)
    duri(scout)
    return root
