"""Lee los textos traducidos del juego original (assets.archondb/lstrings-*.lstrings).

Cada archivo es un mensaje protobuf: campo 1 = código de idioma, campo 3 = entradas con
campo 1 = clave y campo 2 = el texto como lista de puntos de código Unicode (varint).
El APK 1.1.1 trae 300 textos en 10 idiomas (en, es, fr, de, it, pt, ja, ko, zh-Hans, zh-Hant).

Uso suelto: python lstrings.py CARPETA_assets.archondb SALIDA.json
"""
import sys, os, json
def varint(d,i):
    r=s=0
    while True:
        b=d[i]; i+=1; r|=(b&0x7f)<<s; s+=7
        if b<0x80: return r,i
def campos(d):
    i=0
    while i<len(d):
        k,i=varint(d,i); f,t=k>>3,k&7
        if t==0: v,i=varint(d,i); yield f,t,v
        elif t==2:
            n,i=varint(d,i); yield f,t,d[i:i+n]; i+=n
        elif t==5: yield f,t,d[i:i+4]; i+=4
        elif t==1: yield f,t,d[i:i+8]; i+=8
        else: raise ValueError(t)
def leer(path):
    d=open(path,'rb').read(); lang=None; ent={}
    for f,t,v in campos(d):
        if f==1 and t==2: lang=v.decode()
        elif f==3 and t==2:
            key=None; cps=[]
            for f2,t2,v2 in campos(v):
                if f2==1 and t2==2: key=v2.decode()
                elif f2==2 and t2==0: cps.append(v2)
                elif f2==2 and t2==2:
                    j=0
                    while j<len(v2): c,j=varint(v2,j); cps.append(c)
            ent[key]=''.join(map(chr,cps))
    return lang,ent


if __name__ == '__main__':
    carpeta=sys.argv[1]; out={}
    for f in os.listdir(carpeta):
        if f.startswith('lstrings-'):
            l,e=leer(os.path.join(carpeta,f)); out[l]=e
    json.dump(out,open(sys.argv[2],'w',encoding='utf-8'),ensure_ascii=False,indent=1)
    print({k:len(v) for k,v in out.items()})
