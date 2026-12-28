extern int fpu_start(void);
extern int fpu_errno(void);
float a, b, c;
int i; long l; unsigned u;
int main(void) {
    if (fpu_start()) return 1;
    a = 1.5; b = 2.25;
    c = a + b; c = c - a; c = c * b; c = c / a;
    i = (a < b) + (a > b) + (a == b) + (a != b) + (a <= b) + (a >= b);
    i = (int)c; l = (long)c; u = (unsigned)c;
    a = (float)i; a = (float)l; a = (float)u;
    return fpu_errno();
}
