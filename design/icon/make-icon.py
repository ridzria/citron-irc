import math
W=1024
cx,cy,r,stroke=541,512,250,130
def pt(a, rad=r):
    a=math.radians(a); return (cx+rad*math.cos(a), cy+rad*math.sin(a))
s=pt(-40); e=pt(40)
# tail on the lower left of the ring, pointing down-left
t1=pt(118, r+10); t2=pt(150, r+10); tip=pt(132, r+150)
def icon(bg, dots=False):
    d=f'<circle cx="{cx-85}" cy="{cy}" r="30" fill="#FFE45A"/><circle cx="{cx+5}" cy="{cy}" r="30" fill="#FFE45A"/><circle cx="{cx+95}" cy="{cy}" r="30" fill="#FFE45A"/>' if dots else ""
    lx,ly=pt(-40, r+10)
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{W}" viewBox="0 0 {W} {W}"><defs>
<linearGradient id="bg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{bg[0]}"/><stop offset="1" stop-color="{bg[1]}"/></linearGradient>
<filter id="shadow" x="-25%" y="-25%" width="150%" height="150%"><feDropShadow dx="0" dy="16" stdDeviation="20" flood-opacity="0.30"/></filter>
<linearGradient id="yellow" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFE45A"/><stop offset="1" stop-color="#F5B50E"/></linearGradient>
<linearGradient id="leaf" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#5FD08A"/><stop offset="1" stop-color="#1E9A57"/></linearGradient>
</defs>
<rect x="100" y="100" width="824" height="824" rx="185" fill="url(#bg)"/>
<g filter="url(#shadow)">
<path d="M{t1[0]:.0f},{t1[1]:.0f} L{tip[0]:.0f},{tip[1]:.0f} L{t2[0]:.0f},{t2[1]:.0f} Z" fill="#F5BA14" stroke="#F5BA14" stroke-width="24" stroke-linejoin="round"/>
<path d="M {s[0]:.1f} {s[1]:.1f} A {r} {r} 0 1 0 {e[0]:.1f} {e[1]:.1f}" fill="none" stroke="url(#yellow)" stroke-width="{stroke}" stroke-linecap="round"/>
<path transform="translate({lx-25:.0f} {ly-35:.0f}) rotate(-35) scale(0.95)" d="M0,0 C40,-70 130,-90 190,-60 C150,10 70,40 0,0 Z" fill="url(#leaf)"/>
<path transform="translate({lx-25:.0f} {ly-35:.0f}) rotate(-35) scale(0.95)" d="M8,-4 C70,-40 120,-52 170,-56" stroke="#1B7A45" stroke-width="7" fill="none" stroke-linecap="round"/>
{d}
</g>
<line x1="512" y1="100" x2="512" y2="924" stroke="#FF3B30" stroke-width="3" opacity="0" />
</svg>'''
for n,(bg,dots) in {"C1":(("#22325E","#111A36"),False),"C2":(("#22325E","#111A36"),True),"C3":(("#155E63","#0A3236"),False),"C4":(("#2B2E33","#121417"),False)}.items():
    open(f"icon-{n}.svg","w").write(icon(bg,dots))
# guide version for checking centring
g=icon(("#22325E","#111A36")).replace('opacity="0"','opacity="0.9"').replace('</svg>','<line x1="100" y1="512" x2="924" y2="512" stroke="#FF3B30" stroke-width="3" opacity="0.9"/></svg>')
open("guide.svg","w").write(g)
