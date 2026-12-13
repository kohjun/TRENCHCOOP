"""Resurface three sculpted aliens. Blender coordinates: Z up, -Y forward.

The dense sculpt is voxel remeshed before construction of the animation cage.
The cage has custom orbital rings and a continuous longitude UV across the face.
Only the two crown caps end in triangle fans, away from the facial features.
"""
import bpy
from math import sin,cos,tau,pi,asin,atan2,sqrt,exp
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from superette import mesh,stroke
from parts import ball,pivot,palette,mats


class Visage:
    def __init__(self,root,role,name,pos,size,tone,taper,slant):
        self.head=pivot(role,pos,root)
        self.w,self.d,self.h=size
        self.role,self.name,self.tone=role,name,tone
        self.taper=taper
        self.a=slant
        self.z0=-.116 if role!='Scout' else -.166
        self.rx,self.rz={'Captain':(.382,.242),'Picker':(.376,.273),'Scout':(.355,.226)}[role]
        self.cx=.42
        self.cos,self.sin=cos(slant),sin(slant)
        self.eyes=pivot(role+"Eyes",(0,0,self.z0*self.h),self.head)
        self.skin='skin_'+name.lower()
        palette({self.skin:dict(Nuri="73edb5",Moa="ff99bd",Duri="82adff")[name]})

    def surface(self,a,b):
        z=sin(b)
        x=sin(a)*cos(b)*(1+self.taper*z)
        y=.13*z-cos(a)*cos(b)*(1+.13*z)
        if abs(a)<pi*.5:
            # Cheekbone, brow, indented socket, bridge and lower lip. All
            # displacements live on one closed surface, including the jaw.
            dx=abs(x)-self.cx
            dz=z-self.z0
            u=(dx*self.cos+dz*self.sin)/self.rx
            v=(dz*self.cos-dx*self.sin)/self.rz
            r=sqrt(u*u+v*v*(1+.4*u*u))
            bump=(.071*exp(-1.4*r*r)-.036*exp(-((r-1.055)/.22)**2)
                -.05*exp(-((abs(x)-.5)/.265)**2-((z+.415)/.18)**2)
                -.052*exp(-(x/.12)**2-((z+.318)/.133)**2)
                -.026*exp(-(x/.254)**2-((z+.57)/.098)**2)
                -.028*exp(-(dx/.35)**2-((z-.218)/.159)**2))
            y+=bump*min(1,cos(a)*4)*cos(b)
        return x*self.w,y*self.d,z*self.h

    def uv(self,x,z):
        b=asin(z)
        return (asin(x/((1+self.taper*z)*cos(b))),b)

    def point(self,x,z,lift=0):
        px,py,pz=self.surface(*self.uv(x,z))
        return px,py-lift*self.d,pz

    def orbit(self,s,u,v):
        return (s*(self.cx+self.rx*u*self.cos-self.rz*v*self.sin),
                self.z0+self.rx*u*self.sin+self.rz*v*self.cos)

    def remesh(self):
        # Independent high-resolution source. Project the organized loops to
        # this surface; never ship the voxel grid to the player.
        n=128
        verts=[self.surface(-pi+tau*x/n,-pi/2+pi*y/(n//2)) for y in range(1,n//2) for x in range(n)]
        faces=[]
        for j in range(n//2-2):
            for i in range(n):
                k=j*n+i
                q=j*n+(i+1)%n
                faces.append((k,q,q+n,k+n))
        top=len(verts)-n
        verts.extend([(0,-.13*self.d,-self.h),(0,.13*self.d,self.h)])
        for i in range(n):
            k=(i+1)%n
            faces.extend([(k,i,len(verts)-2),(top+i,top+k,len(verts)-1)])
        dense=mesh(self.head,self.name+" volume",verts,faces,self.tone)
        bpy.ops.object.select_all(action='DESELECT')
        bpy.context.view_layer.objects.active=dense
        dense.select_set(True)
        dense.data.remesh_voxel_size=min(self.d,self.h)*.024
        bpy.ops.object.voxel_remesh()
        m=dense.data
        tree=BVHTree.FromPolygons([v.co for v in m.vertices],[p.vertices[:] for p in m.polygons])
        print("REMESH",self.name,len(m.polygons),"voxels to orbital loops")
        bpy.data.objects.remove(dense,do_unlink=True)
        bpy.data.meshes.remove(m)
        return tree

    def retopo(self):
        sculpt=self.remesh()
        coords=[];faces=[];uvs=[]
        def vertex(a,b):
            p=Vector(self.surface(a,b))
            hit=sculpt.find_nearest(p)
            if hit and hit[0] is not None:
                p=p.lerp(hit[0],.85)
            coords.append(p)
            uvs.append((a/tau+.5,b/pi+.5))
            return len(coords)-1
        # Longitude spacing leaves the bridge continuous. Each orbit occupies
        # a 12x12 patch of the grid with an exact 48-edge perimeter.
        angles=[0]+[.036+i*.095 for i in range(13)]
        angles += [angles[-1]+(pi-angles[-1])*i/19 for i in range(1,20)]
        rows=[-pi/2+(.5*pi+self.z0-.51)*i/11 for i in range(1,11)]
        rows += [self.z0-.51+i*.085 for i in range(13)]
        rows += [self.z0+.51+(pi*.5-self.z0-.51)*i/13 for i in range(1,13)]
        grid={}
        for j,b in enumerate(rows):
            for i in range(-32,32):
                if 1<abs(i)<13 and 10<j<22:
                    continue
                grid[i,j]=vertex(angles[abs(i)]*(1 if i>0 else -1),b)
        bottom=vertex(0,-pi/2)
        top=vertex(0,pi/2)
        last=len(rows)-1
        for i in range(-32,32):
            k=i+1 if i<31 else -32
            faces.append((grid[k,0],grid[i,0],bottom))
            faces.append((grid[i,last],grid[k,last],top))
            for j in range(last):
                if (1<=i<13 or -13<=i< -1) and 10<=j<22:
                    continue
                faces.append((grid[i,j],grid[k,j],grid[k,j+1],grid[i,j+1]))
        for s in (-1,1):
            # Fit a quad square inside the eye. Map the square boundary to
            # the oval with the same winding as the outer face grid.
            frame=([(i,-6) for i in range(-6,6)]+[(6,j) for j in range(-6,6)]+
                   [(i,6) for i in range(6,-6,-1)]+[(-6,j) for j in range(6,-6,-1)])
            ring=[grid[s*(i+7),j+16] for i,j in frame]
            def circle(i,j):
                t=atan2(j,i)-self.a
                return cos(t),sin(t)*(1-.23*cos(t)**2)
            border=[self.uv(*self.orbit(s,*circle(i,j))) for i,j in frame]
            exterior=[((uvs[n][0]-.5)*tau,(uvs[n][1]-.5)*pi) for n in ring]
            def join(nxt):
                for k in range(len(nxt)):
                    p=(ring[k-1],ring[k],nxt[k],nxt[k-1])
                    faces.append(p if s==1 else p[::-1])
                ring[:]=nxt
            for t in [.26,.5,.70,.86,1.]:
                join([vertex(a+(c-a)*t,b+(d-b)*t) for (a,b),(c,d) in zip(exterior,border)])
            for radius in [.90,.76]:
                join([vertex(*self.uv(*self.orbit(s,u*radius,v*radius))) for u,v in map(lambda p:circle(*p),frame)])
            inner={}
            for i in range(-6,7):
                for j in range(-6,7):
                    u,v=circle(i,j)
                    r=max(abs(i),abs(j))*.10
                    inner[i,j]=vertex(*self.uv(*self.orbit(s,u*r,v*r)))
            join([inner[p] for p in frame])
            for i in range(-6,6):
                for j in range(-6,6):
                    p=(inner[i,j],inner[i+1,j],inner[i+1,j+1],inner[i,j+1])
                    faces.append(p if s==1 else p[::-1])
        skull=mesh(self.head,self.name+" cranium",coords,faces,self.skin)
        m=skull.data
        layer=m.uv_layers.new(name="UVMap")
        for f in m.polygons:
            vtx=f.vertices[:]
            us=[uvs[v][0] for v in vtx if v not in (top,bottom)]
            seam=max(us)-min(us)>.5
            for j,v in zip(f.loop_indices,vtx):
                a,b=uvs[v]
                if seam and a<.25: a+=1
                if v in (top,bottom):
                    a=sum(u+(1 if seam and u<.25 else 0) for u in us)/len(us)
                layer.data[j].uv=(a,b)
        # Keep the control cage light. One level of Catmull-Clark rounds the
        # chin and the head silhouette at presentation distance.
        soft=skull.modifiers.new("Facial subdivision","SUBSURF")
        soft.levels=soft.render_levels=1
        skull["orbital_loops"]=8
        return skull

    def lens(self,s):
        def sample(u,v,r,offset=0):
            x,z=self.orbit(s,u,v)
            x,y,z=self.point(x,z,.028+.19*(1-r*r)+offset)
            return x,y,z-self.z0*self.h
        n=48
        vertices=[sample(0,0,0)]
        uv=[(.5,.5)]
        faces=[]
        for k,r in enumerate([.15,.29,.44,.58,.70,.81,.89,.95,.99,1.012,1.024],1):
            for j in range(n):
                b=tau*j/n
                u=r*cos(b)
                v=r*sin(b)*(1-.245*u*u)
                vertices.append(sample(u,v,r,0 if k<10 else -.022*(k-9)))
                uv.append((.5+.485*u,.5+.485*v))
                a=1+(k-1)*n+j
                c=1+(k-1)*n+(j+1)%n
                f=(a,c,0) if k==1 else (a,c,c-n,a-n)
                faces.append(f if s>0 else f[::-1])
        eye=mesh(self.eyes,"Obsidian eye",vertices,faces,"iris_"+self.name.lower())
        layer=eye.data.uv_layers.new(name="UVMap")
        for loop in eye.data.loops:
            layer.data[loop.index].uv=uv[loop.vertex_index]
        # One side light, small pin and a reflection of the illuminated aisle.
        for dx,dz,rad,tint in [(-.078,.074,.07,"snow"),(.036,-.093,.03,"ice")]:
            u=(dx*s*self.cos+dz*self.sin)/self.rx
            v=(-dx*s*self.sin+dz*self.cos)/self.rz
            x,y,z=sample(u,v,sqrt(u*u+v*v),.011)
            ball(self.eyes,"Reflected star",(x,y,z),(self.w*rad,self.d*rad*.72,self.w*rad),tint,seg=16)
        arc=[]
        for j in range(14):
            b=pi*(1.19+j*.041)
            u=.793*cos(b)
            v=.793*sin(b)*(1-.245*u*u)
            x,y,z=sample(u,v,.793,.012)
            arc.append((x,y,z,.001+.014*self.w*sin(pi*j/13)))
        stroke(self.eyes,"Lower caustic","aura_"+self.name.lower(),arc,2)

    def features(self):
        self.retopo()
        for s in (-1,1):
            self.lens(s)
            ball(self.head,"Nostril",self.point(s*.047,-.382,.004),
                 (.015*self.w,.026*self.d,.034*self.h),"ink",-.21*s,12)
        if self.role=="Picker":
            ball(self.head,"Tiny gasp",self.point(0,-.595,.006),(.111*self.w,.067*self.d,.105*self.h),"ink").rotation_euler.x=.565
            ball(self.head,"Tongue",self.point(0,-.641,.067),(.065*self.w,.023*self.d,.037*self.h),"coral").rotation_euler.x=.565
        else:
            line=[]
            for i in range(-6,7):
                x=i*.037
                z=-.596+(.097 if self.role=="Captain" else .068)*(i/6)**2
                line.append((*self.point(x,z,.012),self.w*(.025-.016*abs(i/6)**4)))
            stroke(self.head,"Secret smile","ink",line,2)
        for s in (-1,1):
            # Colours and stippling are UV painted. These three raised
            # opalescent scales on the temples give the head a tactile edge.
            for x,z,r in [(.813,.091,.035),(.908,.127,.022),(.852,.004,.018)]:
                ob=ball(self.head,"Temple pearl",self.point(x*s,z,.006),(r*self.w,.017*self.d,r*self.h),"aura_"+self.name.lower(),seg=12)
                ob.rotation_euler.z=.8*s
        return self.head


def grey(*args):
    return Visage(*args).features()
