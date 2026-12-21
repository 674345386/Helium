"""Fit camera pixel coordinates to projector UVs from the 19 visible survey marks."""
from math import hypot,sqrt
from subprocess import check_output
import sys
photo=sys.argv[1] if len(sys.argv)>1 else "stage/room/marks.jpg"
data=check_output(['ffmpeg','-loglevel','error','-i',photo,'-pix_fmt','gray','-f','rawvideo','-'])
assert len(data)==1920*1080
anchors=[[(226,279),(389,276),(733,270),(868,267)],[(223,326),(388,324),(735,318),(872,316)],[(216,436),(384,433),(741,428),(880,427)],[(208,552),(380,550),(746,547),(890,547)],[None,(378,614),(749,611),(895,612)]]
corners=[(700.4,564.8),(1007.6,557.6),(1015.2,769.2),(699.2,777.6)]
def solve(M,v):
    a=[[sum(x*y for x,y in zip(c,k)) for k in list(zip(*M))+[v]] for c in zip(*M)]
    for j in range(len(a)):
        r=max(range(j,len(a)),key=lambda i:abs(a[i][j]))
        a[j],a[r]=a[r],a[j]
        a[j]=[x/a[j][j] for x in a[j]]
        for i in range(len(a)):
            if i!=j:a[i]=[x-a[i][j]*y for x,y in zip(a[i],a[j])]
    return [row[-1] for row in a]
def centroid(u,v):
    x,y=round(u*1.536),round(v*1.536)
    sample=[(i+.5,j+.5,data[j*1920+i]) for j in range(y-16,y+17) for i in range(x-16,x+17)]
    mid=226
    pts=[(i,j) for i,j,k in sample if k>mid]
    assert 60<len(pts)<400,(x,y,len(pts),mid)
    return [sum(k)/len(pts) for k in zip(*pts)]
def fit(points):
    M=[]; v=[]
    for x,y,u,w in points:
        M.extend([[1,x,y,0,0,0,-u*x,-u*y],[0,0,0,1,x,y,-w*x,-w*y]])
        v.extend([u,w])
    a,b,c,d,e,f,g,h=solve(M,v)
    def project(x,y):
        q=1+g*x+h*y
        return (a+b*x+c*y)/q,(d+e*x+f*y)/q
    return project
if __name__=='__main__':
    pts=[]
    for row,v in zip(anchors,[.12,.235,.49,.75,.885]):
        for pt,u in zip(row,[.12,.32,.74,.90]):
            if pt:pts.append((*centroid(*pt),int(1920*u)/1920,int(1080*v)/1080))
    for area in (pts,[p for p in pts if .25<p[2]<.8], [p for p in pts if .25<p[2]<.8 and .2<p[3]<.8]):
        warp=fit(area)
        err=[]
        for x,y,u,v in area:
            a,b=warp(x,y)
            err.append(hypot(1280*(a-u),720*(b-v)))
        print('points',len(area),'rms/max at 720p',round(sqrt(sum(e*e for e in err)/len(area)),3),round(max(err),3))
        print('frame corners',[(round(u*1280,2),round(v*720,2)) for u,v in [warp(x,y) for x,y in corners]])
    assert max(err)<2
