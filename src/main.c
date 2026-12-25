#include "zf_common_headfile.h"

int main(void)
{
    clock_init(SYSTEM_CLOCK_80M);
    gpio_init(A14, GPO, GPIO_LOW, GPO_PUSH_PULL);

    while (1) {
        gpio_toggle_level(A14);
        system_delay_ms(1000);
    }
}
