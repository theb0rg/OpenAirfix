#!/usr/bin/env python3
"""Etap 316: nierówność ruchu z OA_JITTER_LOG (mission_game._jitter_log). Prędkość rysowanego modelu i kamery liczona
względem czasu klatki na ekranie (średnia z ±7 klatek — ekran odświeża równo). Mediana |odchylenia| i 90. percentyl
od średniej kroczącej, tylko w ruchu (> 1 j./s); zderzenia (skok > 60 %) pominięte."""
import sys, csv, math, statistics as st
for fn in sys.argv[1:]:
    R=[[float(x) for x in r] for r in csv.reader(open(fn)) if len(r)>=11]
    mv=[math.dist(a[3:6],b[3:6]) for a,b in zip(R,R[1:])]; cv=[math.dist(a[6:9],b[6:9]) for a,b in zip(R,R[1:])]
    dt=[(b[0]-a[0])/1e6 for a,b in zip(R,R[1:])]
    dd=[math.dist(b[3:6],b[6:9]) for b in R[1:]]
    print(f"{fn}: klatek {len(R)}, kl./s {1/st.mean(dt):.0f}, najdłuższa {max(dt)*1000:.0f} ms, >20 ms: {sum(t>.02 for t in dt)}")
    for n,x in (("model",mv),("kamera",cv),("odległość kamery",dd)):
        e=[]
        for i in range(7,len(x)-7):
            w=x[i-7:i+8]; m=sum(w)/15; T=sum(dt[i-7:i+8])
            if sum(mv[i-7:i+8])/T>1.0 and max(dt[i-7:i+8])<.02 and all(abs(q-m)<1.2*m for q in w): e.append(abs(x[i]/m-1))
        e.sort()
        if e: print(f"   {n}: mediana {100*e[len(e)//2]:.2f} %, p90 {100*e[int(len(e)*.9)]:.2f} % (n={len(e)})")
