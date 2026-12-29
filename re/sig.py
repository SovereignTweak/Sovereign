#!/usr/bin/env python3
"""Print method signatures (name + type encoding) for named classes."""
import sys, struct, mmap, bisect
path = sys.argv[1]; targets = set(sys.argv[2:])
_f = open(path,'rb')
mm = mmap.mmap(_f.fileno(), 0, access=mmap.ACCESS_READ)
ncmds,=struct.unpack_from('<I',mm,16); off=32; segs=[]; sects={}
for _ in range(ncmds):
    cmd,cmdsize=struct.unpack_from('<II',mm,off)
    if cmd==0x19:
        sg=mm[off+8:off+24].rstrip(b'\0').decode()
        vm,vs,fo,fs=struct.unpack_from('<QQQQ',mm,off+24); ns,=struct.unpack_from('<I',mm,off+64)
        segs.append((vm,vs,fo,fs)); so=off+72
        for _i in range(ns):
            sn=mm[so:so+16].rstrip(b'\0').decode(); a,s=struct.unpack_from('<QQ',mm,so+32); o,=struct.unpack_from('<I',mm,so+48)
            sects[(sg,sn)]=(a,s,o); so+=80
    off+=cmdsize
segs.sort(); starts=[s[0] for s in segs]
def v2f(v):
    i=bisect.bisect_right(starts,v)-1
    if i<0: return None
    vm,vs,fo,fs=segs[i]
    if v>=vm+vs: return None
    d=v-vm
    return fo+d if d<fs else None
M=(1<<36)-1
def deref(v):
    f=v2f(v)
    if f is None: return None
    r,=struct.unpack_from('<Q',mm,f)
    if r==0 or r>>63: return None
    return (r&M) or None
def cstr(v):
    f=v2f(v)
    if f is None: return None
    e=mm.find(b'\0',f,f+512)
    return mm[f:e].decode('utf-8','replace') if e>0 else None
def meths(mlv, pre, out):
    if not mlv: return
    f=v2f(mlv)
    if f is None: return
    ent,cnt=struct.unpack_from('<II',mm,f); small=bool(ent&0x80000000); esz=ent&0xFFFF
    if esz not in (12,24) or cnt>100000: return
    base=mlv+8
    for i in range(cnt):
        ev=base+i*esz; ef=v2f(ev)
        if ef is None: return
        if small:
            rn,rt=struct.unpack_from('<ii',mm,ef)
            nv=deref(ev+rn) or (ev+rn); tv=ev+4+rt
        else:
            nv=deref(ev); tv=deref(ev+8)
        out.append((pre,cstr(nv),cstr(tv)))
a,s,o=sects.get(('__DATA_CONST','__objc_classlist')) or sects[('__DATA','__objc_classlist')]
for i in range(s//8):
    cv=deref(a+i*8)
    if not cv: continue
    f=v2f(cv+32)
    if f is None: continue
    r,=struct.unpack_from('<Q',mm,f)
    if r>>63: continue
    ro=(r&M)&~7
    nv=deref(ro+24); nm=cstr(nv) if nv else None
    if nm not in targets: continue
    out=[]; meths(deref(ro+32),'-',out)
    isa=deref(cv)
    if isa:
        f2=v2f(isa+32)
        if f2 is not None:
            r2,=struct.unpack_from('<Q',mm,f2)
            if not (r2>>63): meths(deref(((r2&M)&~7)+32),'+',out)
    print("=== %s ===" % nm)
    for p,n,t in out: print("  %s%-55s %s" % (p,n,t))
