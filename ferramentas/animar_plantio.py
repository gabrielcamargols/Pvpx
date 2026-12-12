"""Executar com o .blend aprovado aberto. -- <pasta de saída> <pasta do kit Godot>"""
import bpy, math, sys
from pathlib import Path
from mathutils import Matrix,Vector
out,assets=map(Path,sys.argv[sys.argv.index('--')+1:])
out.mkdir(parents=True,exist_ok=True)
V=Vector;T=Matrix.Translation
def rot(axis,ang):return Matrix.Rotation(ang,4,axis)
def pivot(p,r):return T(p)@r@T(-p)
def sample(f,keys):
 for (a,x),(b,y) in zip(keys,keys[1:]):
  if f<=b:
   t=max(0,min(1,(f-a)/(b-a)));t=t*t*(3-2*t)
   return x*(1-t)+y*t
 return keys[-1][1]
s=bpy.context.scene;r=bpy.data.objects['Rig_Tanuki'];arm=r.data
body=bpy.data.objects['Tanuki_Corpo_e_Mochila'];fork=bpy.data.objects['Estilingue_Mecanico']
scale=r.scale.x
r.animation_data.action=bpy.data.actions['Guarda'];s.frame_set(1)
G={b.name:r.pose.bones[b.name].matrix@b.matrix_local.inverted() for b in arm.bones}
def head(n):return arm.bones[n].head_local.copy()
def focus(obj):
 bpy.ops.object.select_all(action='DESELECT');obj.select_set(True);bpy.context.view_layer.objects.active=obj
focus(r);bpy.ops.object.mode_set(mode='EDIT')
def bone(n,point,end,parent):
 b=arm.edit_bones.new(n);b.head=point;b.tail=end;b.parent=arm.edit_bones[parent]
palm=V((.483,.391,.888));offset=V((-.092,-.042,.146))/scale
rest=palm-offset
bone('Base_Bomba',rest,rest+V((0,.06,0)),'EMao')
bone('Polegar_E',(.427,.35,.911),(.399,.39,.934),'EMao')
bone('Dedos_E',(.48,.35,.89),(.48,.45,.86),'EMao')
bpy.ops.object.mode_set(mode='OBJECT')
mano=body.vertex_groups['EMao']
for name,indices in [('Polegar_E',range(1054,1092)),('Dedos_E',range(980,1054))]:
 grp=body.vertex_groups.new(name=name)
 for i in indices:
  v=body.data.vertices[i];w=1 if name=='Polegar_E' else max(0,min(1,(v.co.y-.35)/.07))
  if w:grp.add([i],w,'REPLACE');mano.add([i],1-w,'REPLACE')
def orient(n,start,end):
 a=head(n);u=arm.bones[n].tail_local-a
 return T(start)@u.rotation_difference(end-start).to_matrix().to_4x4()@T(-a)
def solve(D,n,m,parent,end,hint):
 a=parent@head(n);v=end-a;u=v.normalized();l=arm.bones[n].length;k=arm.bones[m].length
 d=min(l+k-.00001,max(abs(l-k)+.00001,v.length));t=(l*l-k*k+d*d)/(2*d)
 j=a+u*t+(hint-u*hint.dot(u)).normalized()*math.sqrt(max(0,l*l-t*t))
 end=a+u*d;D[n]=orient(n,a,j);D[m]=orient(m,j,end);return end
def hand(D,sd,point,rel,anchor):
 n=sd+'Mao';j=solve(D,sd+'Braco',sd+'Antebraco',D['Peito'],point-rel.to_3x3()@(anchor-head(n)),V((1 if sd=='E' else -1,-.5,-.8)))
 D[n]=T(j)@rel@T(-head(n))
name='Bomba_Invisivel_Colocar'
bpy.data.actions.remove(bpy.data.actions['Bomba_Invisivel'])
act=bpy.data.actions.new(name);act.use_fake_user=True;r.animation_data.action=act
grip=head('Estilingue');footpoint=V((.405,.22,0))/scale
left0=G['EMao']@palm
poses=[(1,left0),(3,V((.51,.14,.83))),(5,V((.74,.18,.86))),(6,V((.75,.24,.75))),(9,footpoint+offset+V((.014,-.012,.065))),(10,footpoint+offset),(11,footpoint+offset),(13,V((.64,.22,.44))),(16,V((.61,.29,.72))),(19,left0)]
prev={}
for f in range(1,20):
 D=dict(G);k=sample(f,[(1,0),(3,.22),(6,.49),(9,.97),(10,1),(11,1),(13,.82),(16,.34),(19,0)])
 lag=sample(f,[(1,0),(4,.12),(7,.41),(11,1),(13,.94),(17,.30),(19,0)])
 D['Bacia']=T(V((.064*k,-.017*k,-.300*k)))@G['Bacia']
 D['Peito']=D['Bacia']@pivot(head('Peito'),rot('Z',.17*k)@rot('Y',.64*k)@rot('X',-.21*k))@G['Bacia'].inverted()@G['Peito']
 D['Cabeca']=T(D['Peito']@head('Cabeca')-G['Cabeca']@head('Cabeca'))@G['Cabeca']@pivot(head('Cabeca'),rot('X',-.08*k)@rot('Y',.06*k))
 for n,parent,ang in [('Mochila','Peito',-.13),('Cauda','Bacia',-.55)]:
  D[n]=D[parent]@G[parent].inverted()@G[n]@pivot(head(n),rot('X',ang*lag))
 for sd in ['D','E']:
  D[sd+'Pe']=G[sd+'Pe']
  solve(D,sd+'Coxa',sd+'Canela',D['Bacia'],D[sd+'Pe']@head(sd+'Pe'),V((.26 if sd=='E' else -.33,1,0)))
 hright=(G['Estilingue']@grip).lerp(V((-.33,.31,.66)),k)
 hand(D,'D',hright,G['DMao'].to_quaternion().to_matrix().to_4x4()@rot('Y',-.33*k),grip)
 hand(D,'E',sample(f,poses),G['EMao'].to_quaternion().slerp(Matrix.Identity(3).to_quaternion(),k).to_matrix().to_4x4(),palm)
 for n in ['Estilingue','Saida','Elastico']:D[n]=D['DMao']@G['DMao'].inverted()@G[n]
 D['Palma_E']=D['EMao']
 # Base acompanha a palma, mantendo o disco paralelo ao chão.
 base=D['EMao']@palm-offset;D['Base_Bomba']=T(base-rest)
 abertura=sample(f,[(1,0),(4,-.12),(9,-.21),(10,.11),(11,.33),(13,.29),(19,0)])
 D['Polegar_E']=D['EMao']@pivot(head('Polegar_E'),rot('Z',abertura))
 D['Dedos_E']=D['EMao']@pivot(head('Dedos_E'),rot('X',abertura*.65))
 if f in (1,19):
  for n in G:D[n]=G[n]
 if f==10:
  err=(base-footpoint).length*scale;print('CONTATO',base*scale,err);assert err<.001
 for b in arm.bones:
  n=b.name;par=b.parent;kw=dict(parent_matrix=D[par.name]@par.matrix_local,parent_matrix_local=par.matrix_local) if par else {}
  m=b.convert_local_to_pose(D[n]@b.matrix_local,b.matrix_local,invert=True,**kw)
  pb=r.pose.bones[n];pb.rotation_mode='QUATERNION';loc,q,_=m.decompose()
  if n in prev:q.make_compatible(prev[n])
  prev[n]=q.copy();pb.location=loc;pb.rotation_quaternion=q
  for prop in ('location','rotation_quaternion'):pb.keyframe_insert(data_path=prop,frame=f,group=n)
act.pose_markers.new('PLANTAR_BOMBA').frame=10
for fc in act.fcurves:
 for key in fc.keyframe_points:key.interpolation='LINEAR'
# Exportação PBR com o albedo original do pacote aprovado.
mats=set(body.data.materials[:]+fork.data.materials[:])
for m in mats:
 nt=m.node_tree;nt.links.new(nt.nodes.get('Principled BSDF').outputs[0],nt.nodes.get('Material Output').inputs[0])
r.animation_data.action=bpy.data.actions['Guarda'];s.frame_set(1)
focus(r);body.select_set(True);fork.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(assets/'Tanuki.glb'),use_selection=True,export_animation_mode='ACTIONS',export_anim_slide_to_zero=True,export_rest_position_armature=True)
for m in mats:
 nt=m.node_tree;nt.links.new(next(n for n in nt.nodes if n.type=='EMISSION').outputs[0],nt.nodes.get('Material Output').inputs[0])
# A bomba de estudo acompanha o mesmo socket usado pelo jogo. Só aparece durante a nova Action.
bpy.ops.import_scene.gltf(filepath=str(assets/'Bomba.glb'))
imported=set(bpy.context.selected_objects);meshes=[o for o in imported if o.type=='MESH']
for o in meshes:
 world=o.matrix_world.copy();o.parent=None;o.data.transform(world);o.matrix_world=Matrix.Identity(4)
focus(meshes[0])
for o in meshes:o.select_set(True)
bpy.ops.object.join();preview=bpy.context.object;preview.name='Bomba na mão · prévia'
for o in imported - set(meshes):
 if o.name in bpy.data.objects:bpy.data.objects.remove(o,do_unlink=True)
preview.parent=r;preview.parent_type='BONE';preview.parent_bone='Base_Bomba';preview.location=(0,-arm.bones['Base_Bomba'].length,0);preview.scale=(.7/scale,)*3
r['Segurando_Bomba']=0.
r.animation_data.action=act
for f,x in [(1,0),(3,1),(9,1),(10,0),(19,0)]:
 r['Segurando_Bomba']=x;r.keyframe_insert(data_path='["Segurando_Bomba"]',frame=f)
for prop in ('hide_render','hide_viewport'):
 dr=preview.driver_add(prop).driver;vr=dr.variables.new();vr.name='segura';vr.targets[0].id=r;vr.targets[0].data_path='["Segurando_Bomba"]';dr.expression='segura < 0.5'
focus(r);s.frame_end=19;s.frame_set(6);bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(out/'Tanuki_Ultimate_R.blend'),compress=True)
