"""Relief alpin du tableau d'accueil, par érosion (loi de puissance du courant, schéma implicite de Braun et Willett).
python3 tools/blender/relief.py <taille> <graine> <sortie.npz>   (demande numba et scipy ; lu par accueil.py)"""
import sys, time
import numba as nb
import numpy as np
@nb.njit(cache=True)
def step(h,u,k,dx,dt,m,talus,al):
    a,b=h.shape; n=a*b; H=h.ravel(); rec=np.arange(n); dist=np.ones(n)
    for i in range(1,a-1):
        for j in range(1,b-1):
            p=i*b+j; best=0.
            for di in (-1,0,1):
                for dj in (-1,0,1):
                    if di==0 and dj==0: continue
                    q=p+di*b+dj; d=dx*(1.41421356 if di*dj!=0 else 1.)
                    s=(H[p]-H[q])/d
                    s*=.55+.9*np.random.random()
                    if s>best: best=s; rec[p]=q; dist[p]=d
    order=np.argsort(H)
    A=np.full(n,dx*dx)
    for z in range(n-1,-1,-1):
        p=order[z]
        if rec[p]!=p: A[rec[p]]+=A[p]
    U=u.ravel()
    for z in range(n):
        p=order[z]
        if rec[p]!=p:
            f=k*dt*A[p]**m/dist[p]
            H[p]=(H[p]+dt*U[p]+f*H[rec[p]])/(1+f)
            lim=H[rec[p]]+al.ravel()[p]*dist[p]
            if H[p]>lim: H[p]=lim
    return H.reshape(a,b)
def noise(n,seed,octs,per):
    from scipy.ndimage import zoom
    r=np.random.default_rng(seed); o=np.zeros((n,n)); a=1.
    for i in range(octs):
        c=per*2**i+3; g=r.random((c,c)); o+=a*zoom(g,n/ (c-1)*1.0,order=3)[:n,:n]; a*=.5
    return (o-o.min())/(o.max()-o.min())
if __name__=="__main__":
    n=int(sys.argv[1]); seed=int(sys.argv[2])
    L=2600.; dx=L/n; y,x=np.mgrid[0:n,0:n]/n      # x : gauche-droite, y=0 : lointain, y=1 : vers la vallée
    nz=noise(n,seed,5,4)
    cone=lambda cx,cy,r,p=1.: np.clip(1-np.hypot(x-cx,(y-cy)*1.1)/r,0,1)**p
    up=.35+1.9*cone(.50,.42,.30)+1.1*cone(.24,.36,.24)+1.0*cone(.78,.34,.25)+.9*cone(.05,.40,.25)+1.0*cone(.98,.44,.25)
    up*=(.72+.56*nz)*np.clip((1-y)/.35,0,1)**.7
    from scipy.ndimage import gaussian_filter
    h=up*230.+ (noise(n,seed+9,7,6)-.5)*16*np.clip((1-y)/.2,0,1)+(1-y)*60
    al=1.15+1.5*noise(n,seed+30,6,9)**1.3
    t=time.time()
    for i in range(110):
        h=step(h,up*4.2,.030,dx,1.,.45,2.1,al)
        if i%6==5: h=h*.6+.4*gaussian_filter(h,.8)
    h=gaussian_filter(h,.6)
    print(h.max(),time.time()-t)
    np.savez_compressed(sys.argv[3],h=np.round(h*16).astype(np.uint16))
