/* Rechenkern fuer tools/synth_audio_ninja.py: Einzylinder-VIERTAKTER mit offenem Rohr (125 cm3, vier Ventile).
 * Benutzt Gasrohre, Zufall und Drosselformel aus synth_audio.c (wird hier mit eingebunden, dort nichts geaendert).
 *
 * Zylinder als Gasvolumen, Ansaugrohr und Auspuffrohr als Euler-Gleichungen. Auslass oeffnet kurz vor UT bei hohem Restdruck:
 * daraus wird der harte Schlag, der im 0,9 m langen offenen Rohr hin und her laeuft (Klingeln bei c/2L).
 * Restgas entscheidet ueber Aussetzer; Unverbranntes sammelt sich im Rohr und zuendet dort mit angesaugter Luft: Patschen und Schuesse.
 */
#include "synth_audio.c"

/* Ventilhub 0..1: Rampen + runde Kuppe */
static double hub(double a, double auf, double zu){ if (a <= auf || a >= zu) return 0; double s = sin(PI*(a - auf)/(zu - auf)); return s*s*(1 + .45*(1 - s*s)); }
/* V: Zuendmuster (1 = Zuendung an) mit nV Eintraegen, je Arbeitsspiel einer. K: Schuesse [Umdrehungen ab Start der Aufnahme, Waerme J, Lage 0..1, Dauer ms] * nK */
int zt_ninja(const double *Q, int nE, double dxE, const double *AE, int nI, double dxI, const double *AI, int iDros,
	double rpm, double thr, int spr, int warm, int rec, unsigned long long seed, const double *V, int nV, const double *K, int nK,
	float *oE, float *oI, float *oB, float *oZ, float *oF, float *info){
	rs = seed*2654435761ULL + 88172645463325252ULL; for (int i = 0; i < 20; i++) rnd();
	double bore = Q[0], stroke = Q[1], rod = Q[2], cr = Q[3], evo = Q[4]*PI/180, evc = Q[5]*PI/180, ivo = Q[6]*PI/180, ivc = Q[7]*PI/180, aEmax = Q[8], aImax = Q[9];
	double ign = Q[10]*PI/180, bd = Q[11]*PI/180, var = Q[12], TwE = Q[13], frE = Q[14], misf = Q[15], fuel = Q[16], patsch = Q[17], leerl = Q[18], kR = Q[19], kA = Q[20], kB = Q[21];      /* Kat-Einsatz im Rohr: Daempfung 1/s zwischen den Anteilen kA und kB der Rohrlaenge */
	double g = 1.31, gi = 1.38, Ap = PI*bore*bore/4, rr = stroke/2, Vd = Ap*stroke, Vc = Vd/(cr - 1);
	double *Ai = malloc(sizeof(double)*(nI+1)); memcpy(Ai, AI, sizeof(double)*(nI+1));
	{ double full = AI[iDros], a = full*(leerl + (1 - leerl)*pow(thr, 1.25)); for (int i = -1; i <= 1; i++){ double q = i == 0 ? a : (a + full)*.5; if (Ai[iDros+i] > q) Ai[iDros+i] = q; } }
	Pipe E, I; pinit(&E, nE, dxE, g, frE, TwE, 700, AE); pinit(&I, nI, dxI, gi, .008, 315, 300, Ai);
	double w = rpm*2*PI/60, dt = 2*PI/w/spr, mz, ez, mf, Vz;
	Vz = Vc; mz = PA*Vz/(RG*600); ez = PA*Vz/(g-1); mf = 0;
	double qtot = 0, mfr0 = 0, xb0 = 0, tb = bd, muell = 0, luft = 0, altI = 0; int burning = 0; double fires = 0, pur = 0, pmax = 0, imep = 0, patn = 0;
	double pq = 0, pt = 0, pd = 1, plage = .5;                      /* laufender Schuss im Rohr */
	double aZ = ign > 0 ? 4*PI - ign : -ign;                         /* Zuendwinkel im Arbeitsspiel (spaete Zuendung = nach OT) */
	for (int cy = 0; cy < (warm + rec)/2; cy++){
		int ph0 = cy*2 - warm;
		/* ein Arbeitsspiel: a = 0 Zuend-OT, 180 UT, 360 OT Ladungswechsel, 540 UT, 720 */
		for (int s = 0; s < 2*spr; s++){
			double a = 2*PI*(s + .5)/spr;                            /* 0..4PI */
			double th = a; double x = rr*(1 - cos(th)) + rod - sqrt(rod*rod - rr*rr*sin(th)*sin(th)); double v = rr*sin(th)*(1 + rr*cos(th)/sqrt(rod*rod - rr*rr*sin(th)*sin(th)))*w;
			Vz = Vc + Ap*x; double dV = Ap*v*dt; double pz = (g-1)*ez/Vz, Tz = pz*Vz/(mz*RG); if (pz > pmax) pmax = pz; imep += pz*dV;
			/* Zuendung vor OT des naechsten Spiels; die Verbrennung laeuft ueber die Spielgrenze */
			if (!burning && a >= aZ && a < aZ + .05){
				double F = mf/mz; pur += F; burning = 1; tb = bd*(1 + var*.30*gauss())*(1 + 1.1*fmax(0, .78 - F)); if (tb < .35) tb = .35;
				int nr = ph0/2 + (ign > 0 ? 1 : 0); double ok = (rnd() < (F - misf)/.10 ? 1 : 0)*(V[(nr % nV + nV) % nV] > .5), eta = ok*(1 - .55*fmax(0, .80 - F)/.4)*(1 + var*.42*gauss()); if (eta < 0) eta = 0; if (eta > 1.05) eta = 1.05;
				qtot = eta*mf*fuel; mfr0 = fmin(1, eta)*mf; xb0 = 0; if (eta > .05) fires++;
			}
			double dQ = 0;
			if (burning){ double al = a >= aZ ? a - aZ : a - aZ + 4*PI; if (al >= 0){ double y = al/tb, xb = 1 - exp(-5*y*y*y); dQ = qtot*(xb - xb0); mf -= mfr0*(xb - xb0); if (mf < 0) mf = 0; xb0 = xb; if (y > 1.35) burning = 0; } }
			/* Ventile */
			double aE = aEmax*hub(a, evo, evc), aI = aImax*(hub(a, ivo, ivc)); double aEm = AE[0]*.92, aIm = Ai[nI]*.92; aE *= .70; aI *= .66; if (aE > aEm) aE = aEm; if (aI > aIm) aI = aIm;
			double pp = E.P[0] > 0 ? E.P[0] : PA, rp = E.R[0] > 0 ? E.R[0] : .6, Tp = pp/(rp*RG);
			double mE = orif(aE, pz, Tz, pp, Tp, g); { double lim = .3*mz/dt; if (mE > lim) mE = lim; lim = .3*rp*E.V[0]/dt; if (mE < -lim) mE = -lim; }
			double hE = g/(g-1)*RG*(mE > 0 ? Tz : Tp), uE = mE/(rp*AE[0]), FL[3], FR[3]; FL[0] = mE; FL[1] = pp*AE[0] + mE*uE; FL[2] = mE*hE;
			{ double f[3]; int k = nE-1; double r = E.r[k], u = E.m[k]/r, q = (g-1)*(E.e[k] - .5*r*u*u); if (q < 2000) q = 2000; open_end(g, r, u, q, 1, 320, f); for (int j = 0; j < 3; j++) FR[j] = f[j]*AE[nE]; }
			pstep(&E, dt, FL, FR); double mout = FR[0]; for (int i = (int)(kA*nE); i < (int)(kB*nE); i++) E.m[i] /= 1 + dt*kR;
			double pi_ = I.P[nI-1] > 0 ? I.P[nI-1] : PA, ri = I.R[nI-1] > 0 ? I.R[nI-1] : 1.18, Ti = pi_/(ri*RG);
			double mI = orif(aI, pi_, Ti, pz, Tz, gi); { double lim = .2*mz/dt; if (mI < -lim) mI = -lim; if (mI > 3*lim) mI = 3*lim; } double hI = gi/(gi-1)*RG*(mI > 0 ? Ti : Tz);
			double IL[3], IR[3]; IR[0] = mI; IR[1] = pi_*Ai[nI] + mI*mI/(ri*Ai[nI]); IR[2] = mI*hI;
			{ double f[3]; double r = I.r[0], u = I.m[0]/r, q = (gi-1)*(I.e[0] - .5*r*u*u); if (q < 2000) q = 2000; open_end(gi, r, u, q, -1, 293, f); for (int j = 0; j < 3; j++) IL[j] = f[j]*Ai[0]; }
			pstep(&I, dt, IL, IR);
			/* Bilanz Zylinder */
			double F = mf/mz, dm = (mI - mE)*dt, fI = 1;
			if (mI < 0) altI += -mI*(1 - F)*dt; else { double q = mI*dt/3e-5; if (q > .5) q = .5; fI = 1 - fmin(1, altI/3e-5); altI *= 1 - q; }      /* Restgas, das bei Ventilueberschneidung ins Saugrohr schlug */
			mf += (mI > 0 ? mI*fI : mI*F)*dt - (mE > 0 ? mE*F : 0)*dt; mz += dm; if (mz < 1e-8) mz = 1e-8; if (mf < 0) mf = 0; if (mf > mz) mf = mz;
			double hw = 300*(1 + pz/PA*.22)*(Ap*2 + PI*bore*x)*(Tz - 460)*dt; ez += (mI*hI - mE*hE)*dt - pz*dV + dQ - hw; if (ez < 4000*Vz) ez = 4000*Vz;
			/* Rohr: Unverbranntes rein, durch die Muendung raus; zurueckgesaugte Luft */
			if (mE > 0) muell += mE*F*dt; if (mout > 0){ double vol = 0; vol = nE*dxE*AE[nE/2]*.5; double r = mout*dt/vol; if (r > .2) r = .2; muell *= 1 - r; luft *= 1 - r; } else luft -= mout*dt;
			if (muell > 0 && patsch > 0 && pq <= 0 && luft > 2e-7 && rnd() < patsch*dt*muell/2e-6){ pq = fmin(muell, luft*1.0)*fuel*(.35 + .65*rnd()); pd = 3e-4 + 9e-4*rnd(); pt = 0; plage = .15 + .7*rnd(); muell *= .2; luft *= .3; patn++; }
			{ double tr = (cy*2 - warm) + (double)s/spr; for (int k = 0; k < nK; k++) if (tr <= K[4*k] && tr + 1.0/spr > K[4*k]){ pq = K[4*k+1]; plage = K[4*k+2]; pd = K[4*k+3]*1e-3; pt = 0; } }
			if (pq > 0){ double y = pt/pd, r = PI*.5*sin(PI*fmin(1, y))*dt/pd; pt += dt; int c = (int)(plage*(nE-1)), br = nE/7 + 1; double sum = 0; for (int i = -br; i <= br; i++) if (c+i >= 0 && c+i < nE) sum += E.V[c+i]*(1 + cos(PI*i/(br+1.0)));
				for (int i = -br; i <= br; i++) if (c+i >= 0 && c+i < nE) E.e[c+i] += pq*r*(1 + cos(PI*i/(br+1.0)))/sum; if (y >= 1) pq = 0; }
			long o = (long)(cy*2 - warm)*spr + s;
			if (cy*2 >= warm){ oE[o] = (float)mout; oI[o] = (float)(-IL[0]); oB[o] = (float)(E.P[nE*3/4] - PA); oZ[o] = (float)pz; oF[o] = (float)(aE > 0 && pz > pp ? mE*sqrt(fmax(0, pz - pp))/(aE/aEmax + .06) : 0); }
			if (!(ez == ez) || !(E.e[0] == E.e[0])) return cy + 1;
		}
	}
	double cyc = (warm + rec)/2.0; info[0] = (float)(fires/cyc); info[1] = (float)(pur/cyc); info[2] = (float)(pmax/1e5); info[3] = (float)(imep/cyc/Vd/1e5); info[4] = (float)(patn/cyc);
	free(E.V); free(I.V); free(Ai); return 0;
}
