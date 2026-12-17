#!/usr/bin/env python3
"""Random RV32IM program generator + independent ISS.
usage: gen.py SEED NITEMS [--nomul] [--misaligned]  -> prog.hex, expect.txt"""
import random, sys
seed=int(sys.argv[1]); N=int(sys.argv[2]); NOMUL='--nomul' in sys.argv; MIS='--misaligned' in sys.argv
R=random.Random(seed); M32=0xFFFFFFFF
def s32(x): x&=M32; return x-(1<<32) if x>>31 else x
def Rt(f7,rs2,rs1,f3,rd): return (f7<<25)|(rs2<<20)|(rs1<<15)|(f3<<12)|(rd<<7)|0x33
def It(imm,rs1,f3,rd,opc): return ((imm&0xFFF)<<20)|(rs1<<15)|(f3<<12)|(rd<<7)|opc
def St(imm,rs2,rs1,f3): return (((imm>>5)&0x7F)<<25)|(rs2<<20)|(rs1<<15)|(f3<<12)|((imm&0x1F)<<7)|0x23
def Bt(imm,rs2,rs1,f3): return (((imm>>12)&1)<<31)|(((imm>>5)&0x3F)<<25)|(rs2<<20)|(rs1<<15)|(f3<<12)|(((imm>>1)&0xF)<<8)|(((imm>>11)&1)<<7)|0x63
def Ut(imm20,rd,opc): return ((imm20&0xFFFFF)<<12)|(rd<<7)|opc
def Jt(imm,rd): return (((imm>>20)&1)<<31)|(((imm>>1)&0x3FF)<<21)|(((imm>>11)&1)<<20)|(((imm>>12)&0xFF)<<12)|(rd<<7)|0x6F
BASE=30
hot=R.sample(range(1,30),6)
def reg(): return R.choice(hot) if R.random()<0.75 else R.randint(1,29)
def rdreg(): return 0 if R.random()<0.04 else reg()
def li(rd,v):
    hi=((v+0x800)>>12)&0xFFFFF; lo=s32(v-(hi<<12)); lo=((lo+0x800)&0xFFF)-0x800
    return [Ut(hi,rd,0x37), It(lo,rd,0,rd,0x13)]
def simple():
    k=R.random()
    if k<0.30:
        f3,f7=R.choice([(0,0),(0,0x20),(1,0),(2,0),(3,0),(4,0),(5,0),(5,0x20),(6,0),(7,0)]); return Rt(f7,reg(),reg(),f3,rdreg())
    if k<0.42 and not NOMUL: return Rt(1,reg(),reg(),R.randint(0,3),rdreg())
    if k<0.62:
        f3=R.choice([0,2,3,4,6,7]); return It(R.randint(-2048,2047),reg(),f3,rdreg(),0x13)
    if k<0.68:
        f3=R.choice([1,5]); f7=0x20 if (f3==5 and R.random()<0.5) else 0
        return It((f7<<5)|R.randint(0,31),reg(),f3,rdreg(),0x13)
    if k<0.72: return Ut(R.getrandbits(20),rdreg(),0x37)
    if k<0.75: return Ut(R.getrandbits(20),rdreg(),0x17)
    if k<0.88:
        f3=R.choice([0,1,2,4,5]); sz={0:1,1:2,2:4,4:1,5:2}[f3]
        off=R.randrange(-128,128-sz+1,sz)
        if MIS and sz>1 and R.random()<0.15: off=R.randrange(-128,120)|1 if sz==2 else (R.randrange(-128,120)&~3)+R.choice([1,2,3])
        d=rdreg(); d=d if d!=BASE else 0
        return It(off,BASE,f3,d,0x03)
    f3=R.choice([0,1,2]); sz={0:1,1:2,2:4}[f3]; off=R.randrange(-128,128-sz+1,sz)
    if MIS and sz>1 and R.random()<0.15: off=(R.randrange(-128,120)&~3)+R.choice([1,2,3])
    return St(off,reg(),BASE,f3)
prog=[]
for r in range(1,30): prog+=li(r,R.getrandbits(32))
prog+=li(BASE,0x80); prog+=li(31,0)
for w in range(64): prog.append(St(w*4,1+w%29,0,2))
def nrd():
    r=rdreg(); return r if r!=BASE else 0
for _ in range(N):
    k=R.random()
    if k<0.50: prog.append(simple())
    elif k<0.62:                                   # branch over j simple instrs
        j=R.randint(0,3); f3=R.choice([0,1,4,5,6,7])
        prog.append(Bt(4*(j+1),reg(),reg(),f3)); prog+= [simple() for _ in range(j)]
    elif k<0.67:                                   # jal over j
        j=R.randint(0,3); prog.append(Jt(4*(j+1),nrd())); prog+=[simple() for _ in range(j)]
    elif k<0.73:                                   # auipc/addi/jalr
        j=R.randint(0,3); a=R.choice([x for x in range(1,30) if x not in(BASE,)])
        prog+=[Ut(0,a,0x17), It(12+4*j,a,0,a,0x13), It(0,a,0,nrd(),0x67)]+[simple() for _ in range(j)]
    elif k<0.79:                                   # pointer-forwarded load/store
        p=R.choice([x for x in range(1,30)]); f3=R.choice([0,1,2,4,5]); sz={0:1,1:2,2:4,4:1,5:2}[f3]
        off=R.randrange(-128,128-sz+1,sz); prog.append(It(off,BASE,0,p,0x13))
        if R.random()<0.5: d=nrd(); prog.append(It(0,p,f3,d,0x03))
        else: prog.append(St(0,reg(),p,R.choice([0,1,2]) if sz==4 else (0 if sz==1 else R.choice([0,1]))))
    elif k<0.86:                                   # load -> immediate use
        d=R.choice([x for x in range(1,30)]); f3=R.choice([2,0,4,1,5]); sz={0:1,1:2,2:4,4:1,5:2}[f3]
        prog.append(It(R.randrange(-128,128-sz+1,sz),BASE,f3,d,0x03))
        c=R.random()
        if c<0.4: prog.append(Rt(0,d,reg(),0,nrd()))
        elif c<0.7: prog.append(St(0,d,BASE,2))
        else: prog.append(Bt(8,d,reg(),R.choice([0,1,4,5,6,7]))); prog.append(simple())
    elif not NOMUL and k<0.95:                     # mul then dependent / WAW / branch
        d=R.choice([x for x in range(1,30)]); prog.append(Rt(1,reg(),reg(),R.randint(0,3),d))
        c=R.random()
        if c<0.35: prog.append(Rt(0,d,reg(),R.choice([0,4,6,7]),nrd()))
        elif c<0.55: prog.append(It(R.randint(-9,9),reg(),0,d,0x13))
        elif c<0.7: prog.append(simple()); prog.append(simple()); prog.append(Rt(0x20,d,reg(),0,nrd()))
        elif c<0.85: prog.append(Bt(8,d,reg(),R.choice([0,1,4,5,6,7]))); prog.append(simple())
        else: prog.append(St(0,d,BASE,2))
    else: prog.append(simple())
loop=len(prog)*4; prog.append(Jt(0,0))
assert len(prog)<1000
open("prog.hex","w").write("\n".join("%08x"%w for w in prog)+"\n"+"\n".join("00000013" for _ in range(1024-len(prog)))+"\n")
# ---------------- ISS ----------------
x=[0]*32; mem={}; pc=0; mis=0
def ld(a,n): return sum(mem.get(a+i,0)<<(8*i) for i in range(n))
def stb(a,n,v):
    for i in range(n): mem[a+i]=(v>>(8*i))&0xFF
steps=0
while pc!=loop:
    steps+=1; assert steps<200000
    w=prog[pc>>2]; op=w&0x7F; rd=(w>>7)&31; f3=(w>>12)&7; r1=(w>>15)&31; r2=(w>>20)&31; f7=w>>25
    a=x[r1]; b=x[r2]; npc=pc+4; res=None
    immI=s32(((w>>20)&0xFFF)|(0xFFFFF000 if w>>31 else 0))
    if op==0x33:
        if f7==1:
            sa,sb=s32(a),s32(b)
            p={0:sa*sb,1:sa*sb,2:sa*b,3:a*b}[f3]; res=(p&M32) if f3==0 else ((p>>32)&M32)
        else:
            res={0:(a-b if f7 else a+b),1:a<<(b&31),2:int(s32(a)<s32(b)),3:int(a<b),4:a^b,5:(s32(a)>>(b&31)) if f7 else a>>(b&31),6:a|b,7:a&b}[f3]
    elif op==0x13:
        sh=(w>>20)&31
        res={0:a+immI,1:a<<sh,2:int(s32(a)<immI),3:int(a<(immI&M32)),4:a^immI,5:(s32(a)>>sh) if (w>>30)&1 else a>>sh,6:a|immI,7:a&immI}[f3]
    elif op==0x37: res=w&0xFFFFF000
    elif op==0x17: res=pc+(w&0xFFFFF000)
    elif op==0x03:
        addr=(a+immI)&M32; sz={0:1,1:2,2:4,4:1,5:2}[f3]
        if sz>1 and addr%sz: mis+=1; res=0
        else:
            v=ld(addr,sz)
            if f3==0: v=s32(v|(0xFFFFFF00 if v&0x80 else 0))
            if f3==1: v=s32(v|(0xFFFF0000 if v&0x8000 else 0))
            res=v
    elif op==0x23:
        imm=s32((((w>>25)<<5)|((w>>7)&31))|(0xFFFFF000 if w>>31 else 0)); addr=(a+imm)&M32; sz={0:1,1:2,2:4}[f3]
        if sz>1 and addr%sz: mis+=1
        else: stb(addr,sz,b)
    elif op==0x63:
        imm=s32((((w>>31)&1)<<12)|(((w>>7)&1)<<11)|(((w>>25)&0x3F)<<5)|(((w>>8)&0xF)<<1)|(0xFFFFE000 if w>>31 else 0))
        t={0:a==b,1:a!=b,4:s32(a)<s32(b),5:s32(a)>=s32(b),6:a<b,7:a>=b}[f3]
        if t: npc=pc+imm
    elif op==0x6F:
        imm=s32((((w>>31)&1)<<20)|(((w>>12)&0xFF)<<12)|(((w>>20)&1)<<11)|(((w>>21)&0x3FF)<<1)|(0xFFE00000 if w>>31 else 0)); res=pc+4; npc=pc+imm
    elif op==0x67: res=pc+4; npc=(a+immI)&~1
    else: raise Exception("bad op %x"%w)
    if res is not None and rd: x[rd]=res&M32
    pc=npc&M32
with open("expect.txt","w") as f:
    for i in range(1,32): f.write("R %d %08x\n"%(i,x[i]))
    for wd in range(64): f.write("M %d %08x\n"%(wd,ld(wd*4,4)))
    f.write("F %d 0 0\n"%mis)
print("seed",seed,"words",len(prog),"iss_steps",steps,"misaligned_events",mis)
