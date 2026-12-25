"""Three shoulder-borne visitors with hand-sculpted clothing in local metres."""
from math import cos, copysign, sin, tau
import bpy
from mathutils import Vector
from parts import pivot, block, palette, finish, mats


def _shape(body, name, bind, vertices, faces, paints):
    """Each material changes at a ring. UV-free albedo keeps the cuffs dye-proof."""
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(ob)
    ob['bind'] = bind
    finish(ob, name, paints[0], body)
    colors = list(dict.fromkeys(paints))
    for col in colors[1:]:
        mesh.materials.append(mats[col])
    slots = {c:i for i,c in enumerate(colors)}
    for poly, paint in zip(mesh.polygons, paints):
        poly.material_index = slots[paint]
    return ob


def _pipe(rows, sides=16, power=1., across=(0,1,0), *, closed=False, normal=None):
    # Parallel-transported sections allow the elbow and wrist to follow
    # separate planes without twisting the skin. A row is (xyz, ru, rv, color).
    xyz = [Vector(row[0]) for row in rows]
    vertices, faces, paints = [], [], []
    axis = Vector(across)
    for i, (p, r, t, paint) in enumerate(rows):
        prev = xyz[i]-xyz[i-1 if closed else max(0,i-1)]
        ahead = xyz[(i+1)%len(xyz) if closed else min(i+1,len(xyz)-1)]-xyz[i]
        tangent = Vector(normal) if normal else (prev.normalized()+ahead.normalized()).normalized()
        if abs(axis.dot(tangent)) > .995:
            axis = tangent.orthogonal()
        axis = (axis-tangent*axis.dot(tangent)).normalized()
        side = tangent.cross(axis)
        for j in range(sides):
            a = tau*j/sides
            u,v = cos(a),sin(a)
            point = xyz[i]+r*copysign(abs(u)**power,u)*axis+t*copysign(abs(v)**power,v)*side
            vertices.append(tuple(point))
            if i:
                l = (i-1)*sides+j
                m = (i-1)*sides+(j+1)%sides
                faces.append((l,m,m+sides,l+sides))
                paints.append(rows[i-1][3])
    if closed:
        last = len(vertices)-sides
        for j in range(sides):
            k = (j+1)%sides
            faces.append((last+j,last+k,k,j))
            paints.append(rows[-1][3])
    else:
        faces.extend((tuple(reversed(range(sides))),tuple(range(len(vertices)-sides,len(vertices)))))
        paints.extend((rows[0][3],rows[-1][3]))
    return vertices,faces,paints


def _profile(body, name, bind, rows, x=0, power=.81, n=20):
    # Cross sections are horizontal even as the front swells at the toe.
    verts, faces, colors = [], [], []
    for i, (z, rx, ry, center, mat) in enumerate(rows):
        for j in range(n):
            u,v = cos(tau*j/n),sin(tau*j/n)
            verts.append((x+rx*copysign(abs(u)**power,u),center+ry*copysign(abs(v)**power,v),z))
            if i:
                l = (i-1)*n+j
                m = (i-1)*n+(j+1)%n
                faces.append((l,m,m+n,l+n))
                colors.append(rows[i-1][4])
    faces.extend((tuple(reversed(range(n))),tuple(range(len(verts)-n,len(verts)))))
    colors.extend((rows[0][4],rows[-1][4]))
    return _shape(body,name,bind,verts,faces,colors)


def _sweep(body,name,bind,points,tone,sides=14):
    rows = [(p[:3],p[3],p[3],tone) for p in points]
    return _shape(body,name,bind,*_pipe(rows,sides))


def _band(body, name, bind, pos, direction, r, trim):
    pos,axis = Vector(pos),Vector(direction).normalized()
    profile = [(-.033,.77,"suit"),(-.029,.94,"suit"),(-.021,1.,trim),(-.005,1.,trim),
               (.001,1.01,"milk"),(.014,1.01,"milk"),(.019,1.,trim),(.028,.95,trim),
               (.031,.78,trim)]
    rows = [(pos+axis*d,r*t,r*t,col) for d,t,col in profile]
    return _shape(body,name,bind,*_pipe(rows,16))


def _block(body, name, bind, pos, dims, col, bevel, roll=0):
    ob = block(body,name,pos,dims,col,bevel,roll)
    ob['bind'] = bind
    return ob


def _arm(body, s, h, tone, trim, path):
    # Contoured upper arm -> bent elbow -> forearm. The cuff sits on
    # the final tangent with the hand socket buried under its far edge.
    points = [(s*x,y,h+z,r) for x,y,z,r in path]
    _sweep(body,"Forearm","arm",points,tone,18)
    wrist = Vector(points[-1][:3])
    axis = wrist-Vector(points[-2][:3])
    _band(body,"Wrist seal","arm",wrist,axis,.074,trim)
    return wrist


def _finger(a,b,c,r):
    # Phalanx and bulbous tips share a slightly bent axis.
    a,b,c = Vector(a),Vector(b),Vector(c)
    axis = (c-b).normalized()
    return [(a,r*.91),(a.lerp(b,.64),r*.96),(b,r*.88),(b.lerp(c,.68),r),
            (c,r),(c+axis*r*.59,r*.79),(c+axis*r*.89,r*.44),(c+axis*r,.001)]


def _hand(body,wrist,s,tone,shapes):
    # Merge the palm and its four curved digits in a small local grid.
    # Voxelise only the glove-sized region. Keeping the fingers watertight
    # removes internal faces and sharp intersections at the webs and knuckles.
    verts,faces=[],[]
    for chain in shapes:
        rows=[((s*p[0],p[1],p[2]),r,r,tone) for p,r in chain]
        vs,fs,_ = _pipe(rows,12)
        offset=len(verts)
        verts.extend(vs)
        faces.extend(tuple(x+offset for x in face) for face in fs)
    ob=_shape(body,"Palm","hand",verts,faces,[tone]*len(faces))
    ob.location=wrist
    bpy.context.view_layer.objects.active=ob
    ob.data.remesh_voxel_size=.0068
    bpy.ops.object.voxel_remesh()
    sm=ob.modifiers.new("Soft webbing",'SMOOTH')
    sm.iterations=4
    sm.factor=.77
    dec=ob.modifiers.new("Even silhouette",'DECIMATE')
    dec.ratio=.14
    for mod in (sm,dec):
        bpy.ops.object.modifier_apply(modifier=mod.name)
    for face in ob.data.polygons:
        face.use_smooth=True
    return ob


# These local centres are also used by the Blender armature and Godot pivots.
SUPPORT_SHOULDER = (.215, 0., -.128)
SUPPORT_ELBOW = (.579, -.042, -.153)
SUPPORT_WRIST = (.589, -.087, .013)


def support(body, s, h, tone, trim):
    # A low, rounded elbow with the cuff outside the shoe, leaving room to
    # rotate the forearm down towards the hip when the passenger steps off.
    def point(x,y,z,r):
        return (s*x,y,h+z,r)
    _sweep(body,"Upper sleeve","arm",[
        point(.291,.018,-.132,.078), point(.398,.016,-.162,.088),
        point(.461,.002,-.174,.091), point(.523,-.021,-.173,.088),
        point(*SUPPORT_ELBOW,.078), point(.611,-.047,-.145,.065),
        point(.639,-.049,-.136,.038), point(.648,-.05,-.131,.009)],tone,18)
    # The socket is spherical at the root. It stays capped in every pose.
    _sweep(body,"Forearm","arm",[
        point(.569,-.04,-.228,.009), point(.572,-.04,-.215,.044),
        point(.575,-.041,-.19,.066), point(*SUPPORT_ELBOW,.079),
        point(.587,-.051,-.114,.079), point(.593,-.062,-.075,.073),
        point(.594,-.074,-.031,.062), point(*SUPPORT_WRIST,.051)],tone,20)
    wrist=Vector(point(*SUPPORT_WRIST,0.)[:3])
    _band(body,"Wrist seal","arm",wrist,(-.005*s,-.013,.044),.065,trim)
    # Three rounded fingertips on the outside wall and a thumb at the toe.
    # Both hands cradle the boot. Neither wrist goes through its sole.
    parts=[[((0,.007,-.016),.043),((-.003,-.006,.025),.051),
            ((-.014,-.018,.057),.065),((-.021,-.019,.076),.054)]]
    for i in (-1,0,1):
        y=-.018+.044*i
        parts.append(_finger((-.018,y,.054),(-.029,y+.007*i,.092),
                             (-.055+.008*abs(i),y+.009*i,.125-.018*abs(i)),.0265))
    parts.append(_finger((-.01,-.047,.03),(-.038,-.081,.055),(-.079,-.097,.071),.029))
    _hand(body,wrist,s,tone,parts)


def runtime_supports(scene):
    # Split only the game mesh. The editable pieces keep their body-space
    # coordinates so the FK/IK source and Blender poses remain independent.
    for role,height in [('Scout',.71),('Picker',.79)]:
        body=scene.objects[role+'Body']
        for s,side in [(-1,'R'),(1,'L')]:
            def local(x,y,z):
                return Vector((s*x,y,height+z))
            origin=local(*SUPPORT_SHOULDER)
            elbow=local(*SUPPORT_ELBOW)
            upper=pivot(role+'Shoulder'+side,origin,body)
            lower=pivot(role+'Elbow'+side,elbow-origin,upper)
            for ob in list(body.children):
                if ob.type!='MESH':
                    continue
                part=ob.name.split('.')[0]
                if part not in {'Deltoid','Upper sleeve','Shoulder pad','Pad underlay',
                                'Grip stripe','Forearm','Wrist seal','Palm'}:
                    continue
                center=ob.matrix_basis @ (sum((Vector(v) for v in ob.bound_box),Vector())/8.)
                if center.x*s<=0:
                    continue
                hinge=part in {'Forearm','Wrist seal','Palm'}
                ob.parent=lower if hinge else upper
                ob.location-=elbow if hinge else origin
    bpy.context.view_layer.update()


def captain_arms(body,s,h,tone,trim):
    wrist=_arm(body,s,h,tone,trim,[
        (.187,.013,-.08,.074),(.267,.004,-.117,.091),(.325,-.008,-.157,.087),
        (.383,-.03,-.216,.082),(.409,-.059,-.256,.074),(.416,-.093,-.29,.069),
        (.409,-.12,-.318,.058),(.393,-.147,-.344,.051)])
    parts=[[((.01,.016,.018),.048),((0,-.014,-.016),.057),
            ((-.004,-.05,-.055),.075),((-.015,-.054,-.082),.064)]]
    for i in (-1,0,1):
        parts.append(_finger((i*.047-.012,-.072,-.073),(i*.051-.022,-.087,-.119),
                             (i*.049-.024,-.076,-.147+.018*abs(i)),.029))
    parts.append(_finger((-.044,-.058,-.034),(-.077,-.081,-.058),(-.09,-.085,-.09),.031))
    _hand(body,wrist,s,tone,parts)


def landing(body, s, top, tone, trim):
    x=s*.385
    _sweep(body,"Deltoid","arm",[(.137*s,0,top-.098,.106),(.233*s,.001,top-.116,.112),
            (.323*s,-.007,top-.127,.116),(.408*s,-.02,top-.129,.112),
            (.47*s,-.018,top-.125,.092),(.504*s,-.014,top-.122,.054),
            (.517*s,-.013,top-.119,.01)],tone,18)
    _block(body,"Shoulder pad","torso",(x,-.05,top-.036),(.28,.33,.072),trim,.03)
    _block(body,"Pad underlay","torso",(x,-.046,top-.067),(.267,.322,.05),"suit",.024)
    for k in (-1,1):
        _block(body,"Grip stripe","torso",(x+k*.038,-.216,top-.035),(.033,.011,.035),"milk",.005,.32*s)


def legs(body,s,bottom,tone,trim):
    # The lower one's legs bend outward at the knees. The two others
    # straddle the head below and transfer weight through the ankle.
    coords = ([(.094,.036,.449,.037),(.125,.04,.423,.075),(.173,.043,.415,.094),
            (.226,.046,.413,.101),(.293,.04,.391,.099),
            (.335,.024,.365,.087),(.352,.001,.328,.081),(.355,-.018,.271,.073)]
            if bottom else
            [(.094,.041,.444,.052),(.133,.046,.415,.085),(.192,.052,.388,.103),(.252,.05,.346,.105),
            (.319,.026,.29,.093),(.348,.015,.252,.087),(.372,.011,.212,.077),
            (.384,.013,.167,.073),(.385,.018,.109,.065)])
    _sweep(body,"Leg","leg",[(s*x,y,z,r) for x,y,z,r in coords],tone,18)
    if bottom:
        return
    x=.385*s
    _block(body,"Contact sole","foot",(x,-.061,.026),(.223,.291,.052),"suit",.021)
    _profile(body,"Moon boot","foot",[
        (.031,.097,.138,-.062,trim),(.043,.112,.148,-.061,trim),
        (.058,.115,.156,-.064,"milk"),(.081,.114,.156,-.064,"milk"),
        (.103,.109,.146,-.061,tone),(.119,.103,.136,-.054,tone),
        (.134,.095,.113,-.026,tone),(.153,.088,.094,.008,trim),
        (.163,.095,.103,.01,trim),(.178,.096,.103,.01,trim),
        (.189,.088,.093,.01,trim),(.19,.066,.071,.01,trim)],x,.69)
    _block(body,"Boot latch","foot",(x,-.091,.163),(.098,.031,.031),"brass",.013)

def _badge(body,z,role,tone):
    # A turned bezel over each pack. Geometry rather than a tiny image keeps
    # the graphic sharp even in the orthographic character turntable.
    sections=[(.268,.105,"suit"),(.293,.116,"suit"),(.301,.114,"brass"),(.307,.108,"brass"),
              (.31,.098,"suit"),(.309,.091,"suit"),(.304,.085,"suit")]
    rows=[((0,y,z),r,r,paint) for y,r,paint in sections]
    # The bevel turns inwards at the glass. Keep every section facing out.
    _shape(body,"Bezel","torso",*_pipe(rows,32,normal=(0,1,0),across=(1,0,0)))
    def mark(label,xy,r,color):
        points=[(x,.316,z+dz,r) for x,dz in xy]
        _sweep(body,label,"torso",points,color,8)
    if role=="CaptainBody":
        # North star.
        for sign in (-1,1):
            _sweep(body,"Compass","torso",[(.076*sign,.318,z,.002),
                (.012*sign,.318,z,.022)],"milk",8)
            _sweep(body,"North star","torso",[(0,.323,z,.031),
                (0,.323,z+sign*.079,.002)],tone,8)
    elif role=="PickerBody":
        _sweep(body,"Palm print","torso",[(0,.306,z-.024,.039),(0,.326,z-.024,.034),
                (0,.333,z-.024,.021),(0,.335,z-.024,.001)],tone,12)
        for x in [-1,0,1]:
            mark("Print",[(x*.032,.007),(x*.041,.059-.016*abs(x))],.013,tone)
        mark("Thumb print",[(-.021,-.032),(-.06,.003)],.014,tone)
    else:
        for r in (.042,.075):
            wave=[((r*cos(tau*i/24),.316,z+r*sin(tau*i/24)),.006,.006,tone) for i in range(24)]
            _shape(body,"Wavefront","torso",*_pipe(wave,8,closed=True))
        mark("Locator",[(0,0),(-.051,.046)],.009,"milk")
        _sweep(body,"Contact","torso",[(0,.316,z,.015),(0,.333,z,.016)],"milk",10)


def _pack(body,height,trim,tone):
    z=height-.157
    _block(body,"Life pack","torso",(0,.2,z),(.401,.175,.308),"suit",.069)
    _block(body,"Enamel shell","torso",(0,.257,z),(.372,.079,.267),trim,.039)
    _badge(body,z,body.name,tone)
    for s in (-1,1):
        x=s*.185
        _profile(body,"Oxygen tank","torso",[
            (z-.132,.023,.03,.188,"suit"),(z-.118,.043,.053,.188,"brass"),
            (z-.09,.041,.055,.188,"suit_panel"),(z-.082,.052,.061,.188,"milk"),
            (z+.065,.052,.061,.188,"milk"),(z+.079,.05,.058,.188,"milk"),
            (z+.091,.043,.053,.188,"suit_panel"),(z+.104,.028,.036,.188,"brass"),
            (z+.126,.025,.028,.188,"brass")],x,1,12)
        for k in (-1,0,1):
            _block(body,"Vent","torso",(.142*s,.298,z+.043*k),(.021,.011,.022),
                   "suit" if k<1 else "ice",.005)


def alien(role,parent,floor,height,tone,trim,arm):
    body=pivot(role,(0,0,floor),parent)
    bottom=role=="ScoutBody"
    upper=role=="CaptainBody"
    waist=.422 if bottom else .395
    span=height-waist
    # One continuous, tailored pressure suit with a raised rib at the waist.
    rows=[(-.151,.097,.08,.039,"suit"),(-.119,.153,.128,.036,"suit"),
          (-.055,.198,.16,.023,"suit"),(.065,.236,.178,.018,"suit"),
          (.156,.242,.186,.003,"suit_panel"),(.206,.244,.188,.0,"suit_panel"),
          (.222,.258,.196,.0,"suit"),(.25,.266,.204,.0,trim),
          (.309,.267,.205,.0,trim),(.336,.26,.198,.0,"suit"),
          (.413,.25,.196,-.006,"suit"),(.635,.263,.196,-.007,"suit_panel"),
          (.73,.269,.193,-.005,"suit_panel"),(.809,.26,.182,-.002,tone),
          (.9,.211,.165,-.005,tone),(.947,.166,.144,-.021,"suit")]
    _profile(body,"Pressure suit","torso",[(waist+k*span,x,y,offset,col)
             for k,x,y,offset,col in rows],n=28)
    _profile(body,"Collar","torso",[(height+z,x,y,-.033,c) for z,x,y,c in [
            (-.081,.181,.162,"suit"),(-.065,.204,.175,"suit"),
            (-.054,.206,.177,"milk"),(-.025,.205,.176,"milk"),
            (-.015,.186,.166,"suit"),(-.009,.157,.14,"suit")]],n=24)
    z=waist+span*.56
    for s in (-1,1):
        _sweep(body,"Piping","torso",[(x*s,y,z+dz,w) for x,y,dz,w in [
            (.193,-.144,.081,.012),(.153,-.179,.047,.014),
            (.096,-.197,.025,.015),(.036,-.21,.01,.013)]],"milk",8)
    _block(body,"Insignia","torso",(0,-.21,z+.016),(.065,.025,.065),"brass",.012,.785)
    _block(body,"Zip","torso",(0,-.207,waist+.278*span),(.111,.021,.038),"milk",.009)
    # Curved neck roots carry each head forward over the other player's shins.
    if upper:
        path=[(0,-.026,height-.054,.11),(0,-.056,height+.05,.126),
              (0,-.081,height+.12,.132)]
    else:
        path=[(0,-.04,height-.098,.116),(0,-.094,height-.032,.121),
              (0,-.163,height+.033,.106),(0,-.238,height+.079,.108),
              (0,-.331,height+.127,.114)]
    _sweep(body,"Neck","neck",path,tone,20)
    for s in (-1,1):
        legs(body,s,bottom,tone,trim)
        if not upper:
            landing(body,s,height,tone,trim)
        arm(body,s,height,tone,trim)
    _pack(body,height,trim,tone)
    return body


def stack(coat):
    palette(dict(suit="302842",suit_panel="494264",brass="f7b836",
                 jade_trim="229a78",berry_trim="cf4269",nav_trim="506acc"))
    for name,roughness,metal in [("brass",.27,.47),("suit",.79,0),("suit_panel",.7,0)]:
        mat=mats[name]
        mat.roughness=roughness
        mat.metallic=metal
        bsdf=mat.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Roughness"].default_value=roughness
        bsdf.inputs["Metallic"].default_value=metal
    scout=alien("ScoutBody",coat,-.25,.71,"bluebell","nav_trim",support)
    picker=alien("PickerBody",scout,.71,.79,"pink","berry_trim",support)
    captain=alien("CaptainBody",picker,.79,.738,"mint","jade_trim",captain_arms)
    return scout,picker,captain
