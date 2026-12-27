// Malt, was game/dev/skizze.gd ablegt: gcc -O2 -o skizze skizze.c -lm ; skizze <ordner> <breite> <hoehe>   -> 000.ppm ...
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <dirent.h>
typedef struct { char n[64]; int nv, ni, je, co; float *v, *g, *c; int *ix, *kn; } Netz;
static Netz L[4000]; static int nl; static char ord[512]; static int W, H; static float *zb, *cb;
static Netz *hol(const char *n) {
  for (int i = 0; i < nl; i++) if (!strcmp(L[i].n, n)) return &L[i];
  char p[700]; snprintf(p, 700, "%s/%s", ord, n); FILE *f = fopen(p, "rb"); if (!f) return 0; Netz *m = &L[nl++]; strncpy(m->n, n, 63); int h[4]; if (fread(h, 4, 4, f) != 4) exit(1); m->nv = h[0]; m->ni = h[1]; m->je = h[2]; m->co = h[3];
  m->v = malloc(12L * m->nv); m->ix = malloc(4L * m->ni); size_t r = fread(m->v, 12, m->nv, f); r += fread(m->ix, 4, m->ni, f);
  if (m->je) { m->kn = malloc(4L * m->nv * m->je); m->g = malloc(4L * m->nv * m->je); r += fread(m->kn, 4, (long)m->nv * m->je, f); r += fread(m->g, 4, (long)m->nv * m->je, f); }
  if (m->co) { m->c = malloc(16L * m->nv); r += fread(m->c, 16, m->nv, f); } fclose(f); (void)r; return m; }
static void mul(const float *m, const float *p, float *o) { for (int i = 0; i < 3; i++) o[i] = m[i * 4] * p[0] + m[i * 4 + 1] * p[1] + m[i * 4 + 2] * p[2] + m[i * 4 + 3]; }
static void lies(FILE *f, float *m) { for (int i = 0; i < 12; i++) if (fscanf(f, "%f", &m[i]) != 1) exit(2); }
static float K[12], fo; static float *Q, *P; static long qn;
static void dreieck(int a, int b, int c, const float *fa) {
  float *A = P + 3 * a, *B = P + 3 * b, *C = P + 3 * c; float u[3], v[3], n[3]; for (int i = 0; i < 3; i++) { u[i] = B[i] - A[i]; v[i] = C[i] - A[i]; }
  n[0] = u[1] * v[2] - u[2] * v[1]; n[1] = u[2] * v[0] - u[0] * v[2]; n[2] = u[0] * v[1] - u[1] * v[0]; float l = sqrtf(n[0] * n[0] + n[1] * n[1] + n[2] * n[2]); if (l < 1e-12f) return;
  float *a2 = Q + 3 * a, *b2 = Q + 3 * b, *c2 = Q + 3 * c; if (a2[2] < .05f || b2[2] < .05f || c2[2] < .05f) return;
  float vz = n[0] * K[8] + n[1] * K[9] + n[2] * K[10]; float s = vz < 0 ? -1.f : 1.f; float li = s * (n[0] * -.42f + n[1] * .78f + n[2] * .46f) / l; float hell = .46f + .62f * (li > 0 ? li : 0) + .10f * fabsf(vz) / l;
  int x0 = floorf(fminf(a2[0], fminf(b2[0], c2[0]))), x1 = ceilf(fmaxf(a2[0], fmaxf(b2[0], c2[0]))), y0 = floorf(fminf(a2[1], fminf(b2[1], c2[1]))), y1 = ceilf(fmaxf(a2[1], fmaxf(b2[1], c2[1]))); if (x0 < 0) x0 = 0; if (y0 < 0) y0 = 0; if (x1 >= W) x1 = W - 1; if (y1 >= H) y1 = H - 1;
  float d = (b2[0] - a2[0]) * (c2[1] - a2[1]) - (b2[1] - a2[1]) * (c2[0] - a2[0]); if (fabsf(d) < 1e-9f) return;
  for (int y = y0; y <= y1; y++) for (int x = x0; x <= x1; x++) { float px = x + .5f, py = y + .5f; float w1 = ((px - a2[0]) * (c2[1] - a2[1]) - (py - a2[1]) * (c2[0] - a2[0])) / d, w2 = ((b2[0] - a2[0]) * (py - a2[1]) - (b2[1] - a2[1]) * (px - a2[0])) / d; float w0 = 1 - w1 - w2; if (w0 < 0 || w1 < 0 || w2 < 0) continue;
    float iz = w0 / a2[2] + w1 / b2[2] + w2 / c2[2]; long i = (long)y * W + x; if (iz <= zb[i]) continue; zb[i] = iz; for (int k = 0; k < 3; k++) cb[i * 3 + k] = fa[k] * hell; } }
int main(int n, char **a) {
  strcpy(ord, a[1]); int w = atoi(a[2]), h = atoi(a[3]); W = w * 2; H = h * 2; zb = malloc(4L * W * H); cb = malloc(12L * W * H); static float bones[400][12]; char art[8];
  for (int b = 0; b < 999; b++) { char p[700]; snprintf(p, 700, "%s/%03d.sz", ord, b); FILE *f = fopen(p, "r"); if (!f) break;
    for (long i = 0; i < (long)W * H; i++) { zb[i] = 0; cb[i * 3] = .74f; cb[i * 3 + 1] = .80f; cb[i * 3 + 2] = .86f; }
    while (fscanf(f, "%7s", art) == 1) {
      if (art[0] == 'K') { lies(f, K); if (fscanf(f, "%f", &fo) != 1) return 3; }
      else if (art[0] == 'B') { int k; if (fscanf(f, "%d", &k) != 1) return 3; for (int i = 0; i < k; i++) lies(f, bones[i]); }
      else { char nm[64]; int sk; float fa[3], M[12]; if (fscanf(f, "%63s %d %f %f %f", nm, &sk, fa, fa + 1, fa + 2) != 5) return 3; lies(f, M); Netz *m = hol(nm); if (!m) continue;
        if (m->nv > qn) { qn = m->nv; Q = realloc(Q, 12 * qn); P = realloc(P, 12 * qn); } float F = H * .5f / tanf(fo * .5f * 3.14159265f / 180);
        for (int i = 0; i < m->nv; i++) { float *o = P + 3 * i; if (sk && m->je) { o[0] = o[1] = o[2] = 0; for (int j = 0; j < m->je; j++) { float g = m->g[i * m->je + j]; if (g <= 0) continue; float t[3]; mul(bones[m->kn[i * m->je + j]], m->v + 3 * i, t); for (int k = 0; k < 3; k++) o[k] += g * t[k]; } } else mul(M, m->v + 3 * i, o);
          float t[3]; mul(K, o, t); float z = -t[2]; Q[3 * i + 2] = z; if (z > .01f) { Q[3 * i] = W * .5f + F * t[0] / z; Q[3 * i + 1] = H * .5f - F * t[1] / z; } }
        for (int i = 0; i + 2 < m->ni; i += 3) { int x = m->ix[i]; if (m->co) dreieck(x, m->ix[i + 1], m->ix[i + 2], m->c + 4 * x); else dreieck(x, m->ix[i + 1], m->ix[i + 2], fa); } } }
    fclose(f); snprintf(p, 700, "%s/%03d.ppm", ord, b); f = fopen(p, "wb"); fprintf(f, "P6 %d %d 255\n", w, h);
    for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) for (int k = 0; k < 3; k++) { float s = 0; for (int q = 0; q < 4; q++) s += cb[((long)(y * 2 + q / 2) * W + x * 2 + q % 2) * 3 + k]; s = s * .25f; fputc(s >= 1 ? 255 : (int)(s * 255), f); } fclose(f); }
  return 0; }
