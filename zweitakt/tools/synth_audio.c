/* Rechenkern fuer tools/synth_audio.py (wird dort mit gcc -O3 uebersetzt).
 *
 * zt_motor(): echter Einzylinder-Zweitakter. Kurbelgehaeuse und Zylinder als 0-D-Gasvolumen, Ansaugrohr und Auspuff als
 * quasi-eindimensionale Euler-Gleichungen (Finite Volumen, MUSCL-Hancock + HLL) mit beliebigem Querschnittsverlauf.
 * Wellen laufen, reflektieren an Konen und Prallblechen, steilen sich auf und druecken Frischgas zurueck in den Zylinder.
 * Verbrennung haengt von der Frischgas-Reinheit ab: zu viel Restgas -> Aussetzer -> naechster Takt zuendet kraeftig.
 * Das ergibt "ring-ding-ding" und Viertakten von selbst. Schall = Zeitableitung des Massenstroms an der Muendung.
 *
 * Weitere Funktionen: zeitvariable Filter, Polyblep-Oszillatoren und ein Begrenzer fuer Effekte und Musik.
 */
#include <math.h>
#include <stdlib.h>
#include <string.h>
#define RG 287.0
#define PA 101325.0
#define PI 3.14159265358979323846

static unsigned long long rs = 88172645463325252ULL;
static double rnd(void){ rs ^= rs << 13; rs ^= rs >> 7; rs ^= rs << 17; return (double)(rs >> 11) / 9007199254740992.0; }
static double gauss(void){ double u = rnd() + 1e-12, v = rnd(); return sqrt(-2 * log(u)) * cos(2 * PI * v); }

typedef struct { int n; double dx, g, fr, Tw; const double *A; double *V, *r, *m, *e, *dr, *du, *dp, *R, *U, *P; double F[3]; } Pipe;

static void pinit(Pipe *p, int n, double dx, double g, double fr, double Tw, double T0, const double *A){
	p->n = n; p->dx = dx; p->g = g; p->fr = fr; p->Tw = Tw; p->A = A;
	double *b = calloc((size_t)n * 10, sizeof(double));
	p->V = b; p->r = b + n; p->m = b + 2*n; p->e = b + 3*n; p->dr = b + 4*n; p->du = b + 5*n; p->dp = b + 6*n; p->R = b + 7*n; p->U = b + 8*n; p->P = b + 9*n;
	for (int i = 0; i < n; i++){ p->V[i] = dx * .5 * (A[i] + A[i+1]); p->r[i] = PA / (RG * T0); p->m[i] = 0; p->e[i] = PA / (g - 1); }
}
static inline double mm(double a, double b){ if (a*b <= 0) return 0; double c = (a+b)*.5; double A = 2*fabs(a), B = 2*fabs(b), C = fabs(c); double k = A < B ? A : B; if (C < k) k = C; return c > 0 ? k : -k; }

static void hll(double g, double r1, double u1, double p1, double r2, double u2, double p2, double *f){
	double c1 = sqrt(g*p1/r1), c2 = sqrt(g*p2/r2);
	double sl = fmin(u1 - c1, u2 - c2), sr = fmax(u1 + c1, u2 + c2);
	double e1 = p1/(g-1) + .5*r1*u1*u1, e2 = p2/(g-1) + .5*r2*u2*u2;
	double a0 = r1*u1, a1 = r1*u1*u1 + p1, a2 = u1*(e1+p1), b0 = r2*u2, b1 = r2*u2*u2 + p2, b2 = u2*(e2+p2);
	if (sl >= 0){ f[0]=a0; f[1]=a1; f[2]=a2; return; }
	if (sr <= 0){ f[0]=b0; f[1]=b1; f[2]=b2; return; }
	double d = 1/(sr-sl);
	f[0] = (sr*a0 - sl*b0 + sl*sr*(r2-r1))*d; f[1] = (sr*a1 - sl*b1 + sl*sr*(r2*u2-r1*u1))*d; f[2] = (sr*a2 - sl*b2 + sl*sr*(e2-e1))*d;
}
/* Offenes Ende zur Umgebung. dir=+1: Ende rechts. Liefert Fluss je Flaeche in +x-Richtung. */
static void open_end(double g, double r, double u, double p, int dir, double T0, double *f){
	double c = sqrt(g*p/r), un = u*dir, pb = PA, rb, ub;
	if (un >= c){ f[0] = r*u; f[1] = r*u*u + p; f[2] = u*(g/(g-1)*p + .5*r*u*u); return; }
	double cb = c * pow(pb/p, (g-1)/(2*g)); ub = un + 2/(g-1)*(c - cb); rb = g*pb/(cb*cb);
	if (ub < 0){ rb = PA/(RG*T0); double cc = sqrt(g*pb/rb); ub = un + (p - pb)/(r*c); if (ub < -.7*cc) ub = -.7*cc; pb = PA - .5*rb*ub*ub; if (pb < .5*PA) pb = .5*PA; }
	ub *= dir; f[0] = rb*ub; f[1] = rb*ub*ub + pb; f[2] = ub*(g/(g-1)*pb + .5*rb*ub*ub);
}
/* ein Zeitschritt. FL/FR = Fluesse * Flaeche an den Enden (3 Werte) */
static void pstep(Pipe *p, double dt, const double *FL, const double *FR){
	int n = p->n; double g = p->g, k = dt/p->dx*.5; const double *A = p->A; double *R = p->R, *U = p->U, *P = p->P;
	for (int i = 0; i < n; i++){ double r = p->r[i]; if (r < 1e-3) r = p->r[i] = 1e-3; double u = p->m[i]/r; double pr = (g-1)*(p->e[i] - .5*r*u*u); if (pr < 2000){ pr = 2000; p->e[i] = pr/(g-1) + .5*r*u*u; } R[i] = r; U[i] = u; P[i] = pr; }
	p->dr[0]=p->du[0]=p->dp[0]=p->dr[n-1]=p->du[n-1]=p->dp[n-1]=0;
	for (int i = 1; i < n-1; i++){ p->dr[i] = mm(R[i]-R[i-1], R[i+1]-R[i]); p->du[i] = mm(U[i]-U[i-1], U[i+1]-U[i]); p->dp[i] = mm(P[i]-P[i-1], P[i+1]-P[i]); }
	double f0 = FL[0], f1 = FL[1], f2 = FL[2];
	double pl_r, pl_u, pl_p; int have = 0;
	for (int i = 0; i < n; i++){
		double g0, g1, g2;
		/* Hancock-Vorhersage in Primitivvariablen */
		double r = R[i] - k*(U[i]*p->dr[i] + R[i]*p->du[i]);
		double u = U[i] - k*(U[i]*p->du[i] + p->dp[i]/R[i]);
		double q = P[i] - k*(g*P[i]*p->du[i] + U[i]*p->dp[i]);
		if (i > 0){ /* Fluss links der Zelle i mit gespeichertem linken Zustand */
			double rr = r - .5*p->dr[i], uu = u - .5*p->du[i], pp = q - .5*p->dp[i]; double f[3];
			if (rr < 1e-3) rr = 1e-3; if (pp < 1000) pp = 1000;
			hll(g, pl_r, pl_u, pl_p, rr, uu, pp, f); g0 = f[0]*A[i]; g1 = f[1]*A[i]; g2 = f[2]*A[i];
			double iv = dt/p->V[i-1]; p->r[i-1] += (f0-g0)*iv; p->m[i-1] += (f1-g1 + P[i-1]*(A[i]-A[i-1]))*iv; p->e[i-1] += (f2-g2)*iv;
			f0 = g0; f1 = g1; f2 = g2;
		}
		pl_r = r + .5*p->dr[i]; pl_u = u + .5*p->du[i]; pl_p = q + .5*p->dp[i]; if (pl_r < 1e-3) pl_r = 1e-3; if (pl_p < 1000) pl_p = 1000; have = 1;
	}
	(void)have;
	{ int i = n-1; double iv = dt/p->V[i]; p->r[i] += (f0-FR[0])*iv; p->m[i] += (f1-FR[1] + P[i]*(A[i+1]-A[i]))*iv; p->e[i] += (f2-FR[2])*iv; }
	/* Wandreibung und Waermeabgabe */
	for (int i = 0; i < n; i++){
		double D = sqrt(2*(A[i]+A[i+1])/PI); double au = fabs(U[i]);
		double tau = 2*p->fr*R[i]*au/D; double fac = 1/(1 + dt*tau/R[i]); double m0 = p->m[i], m1 = m0*fac;
		p->m[i] = m1; p->e[i] += 0; (void)m0;
		double T = P[i]/(R[i]*RG); double h = 2*p->fr*R[i]*(au + 12)*g/(g-1)*RG/D; p->e[i] += dt*h*(p->Tw - T);
	}
}
/* Massenstrom durch Drossel, + = von a nach b */
static double orif(double A, double pa, double Ta, double pb, double Tb, double g){
	if (A <= 0) return 0; double s = 1; if (pb > pa){ double t = pa; pa = pb; pb = t; Ta = Tb; s = -1; }
	double x = pb/pa, xc = pow(2/(g+1), g/(g-1)); if (x < xc) x = xc;
	double y = pow(x, 1/g); double w = 2*g/(g-1)*y*y*(1 - pow(x, (g-1)/g)); if (w < 0) w = 0;
	return s*A*pa/sqrt(RG*Ta)*sqrt(w);
}
/* Q: Parameterfeld, siehe synth_audio_motor.py */
int zt_motor(const double *Q, int nE, double dxE, const double *AE, int nI, double dxI, const double *AI, int iDros,
	double rpm, double thr, int spr, int warm, int rec, unsigned long long seed, int mic,
	float *oE, float *oI, float *oB, float *oZ, float *oF, float *info){
	rs = seed*2654435761ULL + 88172645463325252ULL; for (int i = 0; i < 20; i++) rnd();
	double bore = Q[0], stroke = Q[1], rod = Q[2], eo = Q[3]*PI/180, tr = Q[4]*PI/180, io = Q[5]*PI/180, wE = Q[6], wT = Q[7], wI = Q[8], cr = Q[9], ccr = Q[10];
	double g = 1.33, gi = 1.39, fuel = Q[11], ign = Q[12]*PI/180, bd = Q[13]*PI/180, var = Q[14], TwE = Q[15], frE = Q[16], misf = Q[17];
	double Ap = PI*bore*bore/4, rr = stroke/2, Vd = Ap*stroke, Vc0 = Vd*.8/(cr-1), Vk0 = Vd/(ccr-1);
	#define XP(t) (rr*(1-cos(t)) + rod - sqrt(rod*rod - rr*rr*sin(t)*sin(t)))
	double xE = XP(eo), xT = XP(tr), xI = XP(io);
	double *Ai = malloc(sizeof(double)*(nI+1)); memcpy(Ai, AI, sizeof(double)*(nI+1));
	/* Schieber: Flaeche an der Drosselstelle */
	{ double full = AI[iDros]; double a = full*(.012 + .988*pow(thr, 1.25)); for (int i = -1; i <= 1; i++){ double q = i == 0 ? a : (a + full)*.5; if (Ai[iDros+i] > q) Ai[iDros+i] = q; } }
	Pipe E, I; pinit(&E, nE, dxE, g, frE, TwE, 600, AE); pinit(&I, nI, dxI, gi, .008, 310, 300, Ai);
	double w = rpm*2*PI/60, dt = 2*PI/w/spr;
	double Vz = Vc0 + Ap*XP(PI), mz = PA*Vz/(RG*600), ez = PA*Vz/(g-1), mf = mz*.5;
	double Vk = Vk0, mk = PA*Vk/(RG*320), ek = PA*Vk/(gi-1);
	double qrel = 0, qtot = 0, tb = bd, t0 = -ign, xb0 = 0, Fback = .3, mfr0 = 0; int burning = 0; double fires = 0, pur = 0; 
	double pmax = 0;
	for (int rv = 0; rv < warm + rec; rv++){
		double Fmin = 1, evp = 0;
		for (int s = 0; s < spr; s++){
			double th = 2*PI*(s + .5)/spr - PI;                     /* -PI..PI, 0 = OT */
			double x = XP(th), v = (XP(th + 1e-4) - XP(th - 1e-4))/2e-4*w;
			Vz = Vc0 + Ap*x; Vk = Vk0 + Ap*(stroke - x); double dV = Ap*v*dt;
			double pz = (g-1)*ez/Vz, Tz = pz*Vz/(mz*RG), pk = (gi-1)*ek/Vk, Tk = pk*Vk/(mk*RG);
			if (pz > pmax) pmax = pz;
			/* Zuendung */
			if (!burning && th > t0 && th < t0 + .1){
				burning = 1; double F = mf/mz; pur += F; tb = bd*(1 + var*.35*gauss()) * (1 + .8*fmax(0, .6-F)); if (tb < .25) tb = .25;
				double pfire = (F - misf)/.16; double ok = rnd() < pfire ? 1 : 0; double eta = ok*fmin(1, .55 + .9*(F - misf + .05))*(1 + var*.5*gauss()); if (eta < 0) eta = 0; if (eta > 1) eta = 1;
				qtot = eta*mf*fuel; qrel = 0; xb0 = 0; mfr0 = eta*mf; if (eta > .05) fires++;
			}
			double dQ = 0;
			if (burning && th > t0){ double y = (th - t0)/tb; double xb = 1 - exp(-5*y*y*y); dQ = qtot*(xb - xb0); mf -= mfr0*(xb - xb0); if (mf < 0) mf = 0; xb0 = xb; if (y > 1.4) burning = 0; }
			/* Kanaele */
			double aE = x > xE ? (x - xE)*wE : 0, aT = x > xT ? (x - xT)*wT : 0, aI = x < xI ? (xI - x)*wI : 0;
			double aEm = AE[0]*1.0, aIm = Ai[nI]; aE = aE*.72; if (aE > aEm*.9) aE = aEm*.9; aI *= .7; if (aI > aIm*.9) aI = aIm*.9; aT *= .65;
			/* Auspuffschlitz */
			double pp = E.P[0] > 0 ? E.P[0] : PA, rp = E.R[0] > 0 ? E.R[0] : .6; double Tp = pp/(rp*RG);
			double mE = orif(aE, pz, Tz, pp, Tp, g); double FL[3], FR[3];
			double hE = g/(g-1)*RG*(mE > 0 ? Tz : Tp); { double lim = .3*mz/dt; if (mE > lim) mE = lim; lim = .3*rp*E.V[0]/dt; if (mE < -lim) mE = -lim; }
			double uE = mE/(rp*AE[0]); FL[0] = mE; FL[1] = pp*AE[0] + mE*uE; FL[2] = mE*hE;
			{ double f[3]; int k = nE-1; double r = E.r[k], u = E.m[k]/r, q = (g-1)*(E.e[k] - .5*r*u*u); if (q < 2000) q = 2000; open_end(g, r, u, q, 1, 330, f); for (int j = 0; j < 3; j++) FR[j] = f[j]*AE[nE]; }
			pstep(&E, dt, FL, FR); double mout = FR[0];
			/* Ueberstroemer */
			double mT = orif(aT, pk, Tk, pz, Tz, gi); { double lim = .2*mk/dt; if (mT > lim) mT = lim; lim = .2*mz/dt; if (mT < -lim) mT = -lim; } double hT = gi/(gi-1)*RG*(mT > 0 ? Tk : Tz*.6);
			/* Einlass: Rohr I laeuft von der Muendung (0) zum Gehaeuse (nI) */
			double pi_ = I.P[nI-1] > 0 ? I.P[nI-1] : PA, ri = I.R[nI-1] > 0 ? I.R[nI-1] : 1.18; double Ti = pi_/(ri*RG);
			double mI = orif(aI, pi_, Ti, pk, Tk, gi); double hI = gi/(gi-1)*RG*(mI > 0 ? Ti : Tk);
			double IL[3], IR[3]; IR[0] = mI; IR[1] = pi_*Ai[nI] + mI*mI/(ri*Ai[nI]); IR[2] = mI*hI;
			{ double f[3]; double r = I.r[0], u = I.m[0]/r, q = (gi-1)*(I.e[0] - .5*r*u*u); if (q < 2000) q = 2000; open_end(gi, r, u, q, -1, 293, f); for (int j = 0; j < 3; j++) IL[j] = f[j]*Ai[0]; }
			pstep(&I, dt, IL, IR);
			/* Bilanzen */
			double Fz = mf/mz; if (mE > 0){ double Fo = Fz*.80; Fback += (Fo - Fback)*fmin(1, mE*dt/(.25*mz)); mf -= mE*dt*Fo; } else mf -= mE*dt*Fback*.9;
			mf += (mT > 0 ? mT : mT*Fz)*dt; mz += (mT - mE)*dt; if (mf < 0) mf = 0; if (mf > mz) mf = mz; if (mz < 1e-8) mz = 1e-8;
			double hw = 260*(1 + pz/PA*.25)*(Ap*2 + PI*bore*x)*(Tz - 480)*dt;
			ez += (mT*hT - mE*hE)*dt - pz*dV + dQ - hw; if (ez < 5000*Vz) ez = 5000*Vz;
			mk += (mI - mT)*dt; ek += (mI*hI - mT*hT)*dt + pk*dV - 60*(Ap*6)*(Tk - 340)*dt; if (mk < 1e-8) mk = 1e-8; if (ek < 5000*Vk) ek = 5000*Vk;
			if (mE > evp) evp = mE; if (Fz < Fmin) Fmin = Fz;
			if (rv >= warm){ long o = (long)(rv - warm)*spr + s; oE[o] = (float)mout; oI[o] = (float)(-IL[0]); oB[o] = (float)(E.P[mic] - PA); oZ[o] = (float)pz; oF[o] = (float)(mE); }
			if (!(ez == ez) || !(E.e[0] == E.e[0])) return rv + 1;
		}
	}
	info[0] = (float)(fires/(warm + rec)); info[1] = (float)(pur/(warm + rec)); info[2] = (float)(pmax/1e5);
	free(E.V); free(I.V); free(Ai); return 0;
}

/* ---------------------------------------------------------------- Filter und Oszillatoren fuer Effekte/Musik ---- */
/* Zustandsvariables Filter (TPT), Grenzfrequenz je Abtastwert. mode 0 TP, 1 BP, 2 HP */
void zt_svf(const float *x, float *y, long n, const float *fc, double q, double fs, int mode, double drive){
	double a = 0, b = 0, R = 1/(2*q);
	for (long i = 0; i < n; i++){
		double f = fc[i]; if (f > fs*.45) f = fs*.45; if (f < 10) f = 10; double gg = tan(PI*f/fs);
		double in = x[i]; if (drive > 0) in = tanh(in*drive)/drive;
		double hp = (in - (2*R + gg)*a - b)/(1 + 2*R*gg + gg*gg); double bp = gg*hp + a; a = gg*hp + bp; double lp = gg*bp + b; b = gg*bp + lp;
		if (drive > 0){ a = tanh(a*.5)*2; }
		y[i] = (float)(mode == 0 ? lp : mode == 1 ? bp*2*R : hp);
	}
}
/* Moog-artiges 4-Pol-Tiefpass mit Saettigung */
void zt_ladder(const float *x, float *y, long n, const float *fc, double res, double fs, double drive){
	double s[4] = {0,0,0,0};
	for (long i = 0; i < n; i++){
		double f = fc[i]; if (f > fs*.42) f = fs*.42; if (f < 15) f = 15; double gg = tan(PI*f/fs), G = gg/(1+gg);
		double S = G*G*G*s[0]/(1+gg) + G*G*s[1]/(1+gg) + G*s[2]/(1+gg) + s[3]/(1+gg); double u = (x[i]*drive - res*S)/(1 + res*G*G*G*G); u = tanh(u);
		for (int k = 0; k < 4; k++){ double v = (u - s[k])*G; double o = v + s[k]; s[k] = o + v; u = o; }
		y[i] = (float)(u*(1 + res*.35));
	}
}
static inline double blep(double t, double dt){ if (t < dt){ t /= dt; return t+t-t*t-1; } if (t > 1-dt){ t = (t-1)/dt; return t*t+t+t+1; } return 0; }
/* kind 0 Saege, 1 Rechteck (pw), 2 Dreieck, 3 Sinus. f = Frequenz je Abtastwert. addiert auf y */
void zt_osc(float *y, long n, const float *f, double fs, int kind, double ph, double amp, double pw){
	double p = ph - floor(ph), tri = 0;
	for (long i = 0; i < n; i++){
		double d = f[i]/fs, v;
		if (kind == 3) v = sin(2*PI*p);
		else if (kind == 0) v = 2*p - 1 - blep(p, d);
		else { v = (p < pw ? 1 : -1) + blep(p, d); double q = p + 1 - pw; q -= floor(q); v -= blep(q, d); if (kind == 2){ tri = d*4*v + (1 - d*.5)*tri; v = tri; } }
		y[i] += (float)(v*amp); p += d; if (p >= 1) p -= floor(p);
	}
}
/* Summe gedaempfter Resonatoren (Modalsynthese): y += sum a_k * r_k(x) */
void zt_modal(const float *x, float *y, long n, int m, const double *f, const double *t60, const double *a, double fs){
	for (int k = 0; k < m; k++){
		if (f[k] >= fs*.48) continue; double r = pow(.001, 1/(t60[k]*fs)), c = 2*r*cos(2*PI*f[k]/fs), r2 = r*r, y1 = 0, y2 = 0, g = a[k]*sin(2*PI*f[k]/fs);
		for (long i = 0; i < n; i++){ double v = x[i]*g + c*y1 - r2*y2; y2 = y1; y1 = v; y[i] += (float)v; }
	}
}
/* Kompressor/Seitenkette: liefert Verstaerkung je Abtastwert aus Pegel key */
void zt_comp(const float *key, float *g, long n, double fs, double thr_db, double ratio, double att, double rel, double knee){
	double e = 0, ka = exp(-1/(att*fs)), kr = exp(-1/(rel*fs));
	for (long i = 0; i < n; i++){
		double a = fabs(key[i]); double L = 20*log10(a + 1e-9) - thr_db; double o = L <= -knee ? 0 : L < knee ? (L+knee)*(L+knee)/(4*knee)*(1 - 1/ratio) : L*(1 - 1/ratio);
		e = o > e ? o + (e - o)*ka : o + (e - o)*kr; g[i] = (float)pow(10, -e/20);
	}
}
/* Begrenzer mit Vorausschau, Stereo verschachtelt */
void zt_limit(float *lr, long n, double fs, double ceil_, double rel, int look){
	float *pk = malloc(sizeof(float)*(n + look + 1)); for (long i = 0; i < n; i++){ float a = fabsf(lr[2*i]), b = fabsf(lr[2*i+1]); a = a > b ? a : b; pk[i] = a > ceil_ ? (float)(ceil_/a) : 1.f; } for (int i = 0; i <= look; i++) pk[n+i] = 1.f;
	/* gleitendes Minimum + Glaettung */
	double e = 1, kr = 1 - exp(-1/(rel*fs)); float *mn = malloc(sizeof(float)*n); long *dq = malloc(sizeof(long)*(n + look + 1)); long h = 0, t = 0;
	for (long i = 0; i < n + look; i++){ while (t > h && pk[dq[t-1]] >= pk[i]) t--; dq[t++] = i; if (dq[h] < i - look) h++; if (i >= look) mn[i-look] = pk[dq[h]]; }
	double *box = calloc(look, sizeof(double)); double sum = look; for (int i = 0; i < look; i++) box[i] = 1; int bi = 0;
	for (long i = 0; i < n; i++){ double m = mn[i]; e = m < e ? m : e + (m - e)*kr; sum += e - box[bi]; box[bi] = e; bi = (bi + 1) % look; double q = sum/look; if (q > pk[i]) q = pk[i]; lr[2*i] *= (float)q; lr[2*i+1] *= (float)q; }
	free(pk); free(mn); free(dq); free(box);
}
