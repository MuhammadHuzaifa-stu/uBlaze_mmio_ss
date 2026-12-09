#include "../include/chu_init.h"
#include "../include/gpio_core.h"
#include "../include/vga_core.h"
#include <cstdlib>

void test_start(GpoCore *led_p) {
    int i;

    for (i = 0; i < 20; i++) {
        led_p->write(0x0007);
        sleep_ms(50);
        led_p->write(0x0000);
        sleep_ms(50);
    }
}

void bar_check(GpvCore *bar_p) {
    bar_p->bypass(0);
    sleep_ms(3000);
}

void gray_check(GpvCore *gray_p) {
    gray_p->bypass(0);
    sleep_ms(3000);
    gray_p->bypass(1);
}


void mouse_check(SpriteCore *mouse_p) { 
    int x, y;

    mouse_p->bypass(0);
    // clear top and bottom lines
    for (int i = 0; i < 32; i++) {
        mouse_p->wr_mem(i, 0);
        mouse_p->wr_mem(31 * 32 + i, 0);
    }

    // slowly move mouse pointer
    x = 0;
    y = 0;
    for (int i = 0; i < 80; i++) {
        mouse_p->move_xy(x, y);
        sleep_ms(50);
        x = x + 4;
        y = y + 3;
    }
    sleep_ms(3000);
    // load top and bottom rows
    for (int i = 0; i < 32; i++) {
        sleep_ms(20);
        mouse_p->wr_mem(i, 0x00f);
        mouse_p->wr_mem(31 * 32 + i, 0xf00);
    }
    sleep_ms(3000);
}

void ghost_check(SpriteCore *ghost_p) { 
    int x;
    int y;

    // slowly move the mouse pointer
    ghost_p->bypass(0);
    ghost_p->wr_ctrl(0x1c);
    x = 0;
    y = 100;

    for (int i = 0; i < 156; i++) {
        ghost_p->move_xy(x, y);
        sleep_ms(100);
        x = x + 4;
        if (i == 80) {
            // change to red ghost half way
            ghost_p->wr_ctrl(0x04);
        }
    }
    sleep_ms(3000);
}

void osd_check(OsdCore *osd_p) { 
    osd_p->set_color(0x0f0, 0x001);
    osd_p->bypass(0);
    osd_p->clr_screen();
    for (int i = 0; i < 64; i++) {
        osd_p->wr_char(8 + i, 20, i);
        osd_p->wr_char(8 + i, 21, 64 + i, 1);
        sleep_ms(100);
    }
    sleep_ms(3000);
}

void frame_check(FrameCore *frame_p) { 
    int x;
    int y;
    int color;

    frame_p->bypass(0);
    for (int i = 0; i < 10; i++) {
        frame_p->clr_screen(0x008); // dark green
        for (int j = 0; j < 20; j++) {
            x = rand() % FrameCore::HMAX;
            y = rand() % FrameCore::VMAX;
            color = rand() % 512;
            frame_p->plot_line(160, 120, x, y, color);
        }
        sleep_ms(300);
    }
    sleep_ms(3000);
}

// external core instantiation
GpoCore led(get_slot_addr(BRIDGE_BASE, S2_LED));
GpiCore sw(get_slot_addr(BRIDGE_BASE, S3_SW));

FrameCore frame(FRAME_BASE);

GpvCore bar(get_video_slot_addr(BRIDGE_BASE, V7_BAR));
GpvCore gray(get_video_slot_addr(BRIDGE_BASE, V6_GRAY));

SpriteCore ghost(get_video_slot_addr(BRIDGE_BASE, V3_GHOST), 1024);
SpriteCore mouse(get_video_slot_addr(BRIDGE_BASE, V1_MOUSE), 1024);

OsdCore osd(get_video_slot_addr(BRIDGE_BASE, V2_OSD));

int main() {
    while (1) {
        test_start(&led);
        // bypass any core: all bypassed would show a blue screen
        frame.bypass(1);
        bar.bypass(1);
        gray.bypass(1);
        ghost.bypass(1);
        osd.bypass(1);
        mouse.bypass(1);

        sleep_ms(3000);

        // enable cores
        frame_check(&frame);
        bar_check(&bar);
        gray_check(&gray);
        ghost_check(&ghost);
        osd_check(&osd);
        mouse_check(&mouse);

        while (sw.read(0)) {
            // test composition with different overlays if sw(0) is 1
            mouse.bypass(sw.read(1));
            osd.bypass(sw.read(2));
            ghost.bypass(sw.read(3));
            gray.bypass(sw.read(6));
            bar.bypass(sw.read(7));
            frame.bypass(sw.read(8));
            // set osd parameters
            osd.set_color(0x0f0, sw.read(9));
            // set ghost sprite parameters and ghost color 
            ghost.wr_ctrl(sw.read() >> 11);
        }
    }
}