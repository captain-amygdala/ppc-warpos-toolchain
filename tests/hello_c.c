#include <stdio.h>
#include <stdint.h>
#include <math.h>
int main(void) {
    double d = sqrt(2.0) * 1000.0;
    long long ll = 0x123456789ABCDEF0LL;
    printf("Hello from ppc-warpos-gcc (C)! sqrt(2)*1000=%.4f ll=0x%llx\n", d, ll);
    return 0;
}
