// Test of the column reordering on a made-up frame: both shift directions, in every pass and row parity.
#include "../core/tz8core.c"
int main(void) {
    size_t N = (size_t)HEIGHT * WIDTH; int32_t *v = malloc(N * 4), *f = malloc(N * 4); uint8_t *g = calloc(HEIGHT, 1); int wrong = 0; srand(1);
    if (!v || !f || !g) return 2;
    for (int y = 0; y < HEIGHT; y++) for (int x = 0; x < WIDTH; x++) {
        double s = 900 + 400 * sin(x / 90.0 + y / 200.0) + 200 * sin(y / 37.0); int c = (y % 2) * 2 + x % 2;
        v[(size_t)y * WIDTH + x] = 143 + (int)(s * (c == 1 ? 0.5 : c == 2 ? 0.7 : 1.0)) + rand() % 60; }
    for (int ip = 0; ip < 3; ip++) for (int z = 0; z < 3; z++) for (int par = 0; par < 2; par++) {
        memcpy(f, v, N * 4);
        if (ip) for (int y = 0; y < HEIGHT; y++) if (y % 3 == z && y % 2 == par) for (int k = 0; k < WIDTH / 3; k++) for (int j = 0; j < 3; j++) {
            int yo = y + ORIGIN[ip][j][0]; if (yo >= 0 && yo < HEIGHT) f[(size_t)yo * WIDTH + 3 * k + ORIGIN[ip][j][1]] = v[(size_t)y * WIDTH + 3 * k + j]; }
        char m[4096] = ""; Text T = {m, sizeof m, 0}; int a = fix_columns(f, g, &T); size_t d = 0;
        for (int y = CROP_Y; y < CROP_Y + CROP_H; y++) for (int x = CROP_X; x < CROP_X + CROP_W; x++) d += f[(size_t)y * WIDTH + x] != v[(size_t)y * WIDTH + x];
        if (d || a != (ip ? 1 : 0)) { wrong++; printf("FAIL hypothesis %d pass %d parity %d: %zu pixels differ, %d warnings\n%s", ip, z + 1, par, d, a, m); }
    }
    printf("columns: 18 cases, %d wrong\n", wrong); free(v); free(f); free(g); return wrong != 0;
}
