"""Deterministic UV painting & glTF metal/rough PBR maps. Run in Blender's Python."""
import bpy
import numpy as np
from math import tau


def _write(folder,name,rgb,data=True):
    h,w=rgb.shape[:2]
    rgba=np.ones((h,w,4),np.float32)
    # Byte images take encoded channel values. Blender decodes sRGB on read.
    if not data:
        rgb=np.where(rgb<.0031308,12.92*rgb,1.055*rgb**(1/2.4)-.055)
    rgba[:,:,:3]=np.clip(rgb,0,1)
    img=bpy.data.images.new(name,width=w,height=h,alpha=False)
    img.colorspace_settings.name="Non-Color" if data else "sRGB"
    img.pixels.foreach_set(rgba.ravel())
    img.file_format="PNG"
    img.filepath_raw=str(folder/(name+".png"))
    img.save()
    img.pack()
    return img


def _grid(w,h):
    return np.meshgrid((np.arange(w)+.5)/w,(np.arange(h)+.5)/h)


def _color(rgb):
    x=np.array(rgb,dtype=np.float32)/255
    return np.where(x<.04045,x/12.92,((x+.055)/1.055)**2.4)


def _wash(rgb,swatch,weight):
    return rgb+(_color(swatch)-rgb)*np.clip(weight[:,:,None],0,1)


def _complexion(who):
    u,v=_grid(1024,512)
    angle=(u-.5)*tau
    z=np.sin((v-.5)*tau*.5)
    taper,base,shadow,crown,cheek={
        "nuri":(.355,(104,231,172),(24,153,142),(172,255,193),(255,119,127)),
        "moa":(.257,(255,153,190),(179,63,135),(255,202,183),(254,71,98)),
        "duri":(.36,(116,172,255),(82,69,184),(118,231,253),(248,119,181))
    }[who]
    x=np.abs(np.sin(angle))*np.sqrt(1-z*z)*(1+taper*z)
    front=np.clip(5*np.cos(angle),0,1)
    def dot(a,b,rx,rz,sharp=1):
        r=((x-a)/rx)**2+((z-b)/rz)**2
        return np.exp(-r**sharp)*front
    c=_wash(_color(base),shadow,.48*(1-v)**2+.14*(1-front))
    c=_wash(c,crown,.77*np.maximum(0,z)**1.5)
    c=_wash(c,shadow,.38*dot(.41,-.12,.36,.29))
    c=_wash(c,cheek,.71*dot(.53,-.431,.217,.107,1.45)+.19*dot(0,-.36,.19,.12))
    c=_wash(c,(255,239,201),.94*(dot(.49,-.417,.022,.022,3)+dot(.56,-.393,.018,.017,3)+dot(.59,-.453,.012,.013,3)))
    # Temple dappling follows the sides and continues across the nape.
    for a,b,r in [(.92,.29,.07),(1.12,.34,.027),(1.07,.21,.045),(1.25,.16,.027),
                  (1.56,.15,.056),(1.72,.23,.023),(1.84,.11,.04),(2.13,.03,.025),
                  (2.46,-.06,.044),(2.61,-.18,.027),(2.8,-.19,.014),(2.22,-.03,.029)]:
        c=_wash(c,crown,.8*np.exp(-(((abs(angle)-a)*.86/r)**2+((z-b)/r)**2)**2))
    if who=="moa":
        glyph=dot(0,.399,.076,.083,3)+dot(.235,.332,.048,.053,3)+dot(.39,.24,.024,.027,3)
    elif who=="nuri":
        glyph=dot(0,.462,.033,.106,2)+dot(.131,.395,.024,.058,2)
    else:
        glyph=dot(.298,.42,.042,.05,2)+dot(.377,.339,.023,.026,2)
    return _wash(c,(255,250,206) if who=="moa" else (194,255,245),.94*glyph)


def _lens(who):
    u,v=_grid(512,512)
    u=(u-.5)/.485
    v=(v-.5)/(.485*(1-.245*u*u))
    r=np.hypot(u,v)
    a=np.arctan2(v,u)
    base=_color((18,11,40))
    hue={"nuri":(47,184,188),"moa":(236,99,156),"duri":(89,126,254)}[who]
    rays=.92+.095*np.sin(92*a+6*r)+.067*np.cos(151*a-3*r)
    c=_wash(base,hue,rays*np.exp(-((r-.773)/.15)**2)*np.maximum(0,-v+.06)**2*.65)
    return _wash(c,(83,74,148),.26*np.exp(-((r-.73)/.19)**2)*np.maximum(0,v))


# Base roughness, roughness range, metallic, microscopic relief.
SURFACES={"wool":(.735,.13,0.,.25),"leather":(.415,.134,0.,.16),
          "skin":(.448,.046,0.,.052),"glass":(.159,.014,0.,.008),
          "satin":(.315,.067,.79,.068),"enamel":(.342,.063,0.,.06)}


def _tile(folder,kind):
    rough,delta,metal,height=SURFACES[kind]
    u,v=_grid(256,256)
    rng=np.random.default_rng(7388+list(SURFACES).index(kind))
    grain=rng.standard_normal(u.shape)
    def smooth(scale):
        a,b=np.meshgrid(np.fft.fftfreq(256),np.fft.fftfreq(256))
        g=np.fft.ifft2(np.fft.fft2(grain)*np.exp(-(a*a+b*b)*scale**2)).real
        return g/g.std()
    cloud=smooth(30)
    fine=smooth(3.3)
    if kind=="wool":
        # Alternating over/under weave with a diagonal twill.
        s=np.sin(tau*40*u)
        t=np.sin(tau*40*v)
        g=.41*(s+t)+.39*np.sin(tau*10*(u+v))*(s-t)+.13*grain+.2*cloud
    elif kind=="satin":
        g=.39*fine+.285*cloud+.43*rng.standard_normal((256,1))
    elif kind=="leather":
        g=.53*np.abs(fine)+.31*cloud-.16*grain
    else:
        g=.44*fine+.29*cloud+.09*grain
    normal=np.stack([(np.roll(g,1,axis=k)-np.roll(g,-1,axis=k))*height for k in [1,0]]+
                     [np.ones_like(u)],axis=2)
    normal/=np.linalg.norm(normal,axis=2,keepdims=True)
    mr=np.stack([np.ones_like(u),rough+delta*g,metal*np.ones_like(u)],axis=2)
    return (_write(folder,kind+"_normal",normal*.5+.5),
            _write(folder,kind+"_metalrough",mr))


def _kind(key):
    if key.startswith("iris_") or key=="void":return "glass"
    if key.startswith("skin_") or key in ("mint","bluebell","pink","gill","coral","blossom"):return "skin"
    if key in ("cloth","lapel","inner","canvas","suit","suit_panel","outsole","milk"):return "wool"
    if key in ("hem","belt","cherry","melon","ink"):return "leather"
    if key in ("star","gold","brass"):return "satin"
    return "enamel"


def _project(ob):
    m=ob.data
    if m.uv_layers.active:
        m.uv_layers.active.name="UVMap"
        return
    layer=m.uv_layers.new(name="UVMap")
    basis=ob.matrix_basis.to_3x3()
    for p in m.polygons:
        axis=max(range(3),key=lambda j:abs(p.normal[j]))
        for i in p.loop_indices:
            co=basis @ m.vertices[m.loops[i].vertex_index].co
            layer.data[i].uv=(co[(axis+1)%3]*1.6,co[(axis+2)%3]*1.6)


def dress(scene,target):
    folder=target/"textures"
    folder.mkdir(exist_ok=True)
    tiles={k:_tile(folder,k) for k in SURFACES}
    used=set()
    for ob in scene.objects:
        if ob.type=='MESH':
            _project(ob)
            used.update(m for m in ob.data.materials if m)
    for mat in used:
        key=mat.name
        kind=_kind(key)
        mat["finish"]=kind
        normal,mr=tiles[kind]
        nodes=mat.node_tree.nodes
        link=mat.node_tree.links.new
        bsdf=nodes["Principled BSDF"]
        def node(typ,x,y):
            n=nodes.new("ShaderNode"+typ)
            n.location=(x,y)
            return n
        def src(image,y):
            n=node("TexImage",-840,y)
            n.image=image
            n.label=image.name
            return n.outputs[0]
        if key.startswith(("skin_","iris_")):
            who=key.split("_")[1]
            rgb=(_complexion if kind=="skin" else _lens)(who)
            albedo=_write(folder,key+"_color",rgb,False)
            link(src(albedo,510),bsdf.inputs["Base Color"])
        separate=node("SeparateColor",-425,125)
        link(src(mr,135),separate.inputs[0])
        link(separate.outputs[1],bsdf.inputs["Roughness"])
        link(separate.outputs[2],bsdf.inputs["Metallic"])
        nm=node("NormalMap",-410,-190)
        link(src(normal,-225),nm.inputs["Color"])
        link(nm.outputs[0],bsdf.inputs["Normal"])
        mat.roughness=SURFACES[kind][0]
        mat.metallic=SURFACES[kind][2]
    print("PBR",len(used),"materials",len(tiles),"tiled finishes")
