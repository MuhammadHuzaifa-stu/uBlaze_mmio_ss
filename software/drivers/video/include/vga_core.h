#ifndef VGA_CORE_H
#define VGA_CORE_H

#include <stdint.h>

// The GpvCore class can be used for the bar test-pattern generation core 
// and colorto-grayscale conversion core

class GpvCore {
    public:
        enum {
            BYPASS_REG = 0x2000
        };
        /* methods */
        GpvCore(uint32_t core_base_addr);
        ~GpvCore();
        void wr_mem(int addr, uint32_t color);
        void bypass(int by);
    private:
        uint32_t base_addr;
};

class SpriteCore {
    public:
        enum {
            BYPASS_REG = 0x2000,
            X_REG = 0x2001,
            Y_REG = 0x2002,
            SPRITE_CTRL_REG = 0x2003
        };
        // chroma key
        enum {
            KEY_COLOR = 0
        };
        /* methods */
        SpriteCore(uint32_t core_base_addr, int size);
        ~SpriteCore();
        void wr_mem(int addr, uint32_t color);
        void move_xy(int x, int y);
        void wr_ctrl(int32_t cmd);
        void bypass(int by);
    private:
        uint32_t base_addr;
        int size; // sprite memory size
};

class OsdCore {
    public:
        enum {
            BYPASS_REG = 0x2000,
            FG_CLR_REG = 0x2001,
            BG_CLR_REG = 0x2002
        };
        /* chroma key color and constants */
        enum {
            CHROMA_KEY_COLOR = 0,
            NULL_CHAR = 0x00, // flag for transparent char tile
            CHAR_X_MAX = 80,  // 80 char per row
            CHAR_Y_MAX = 30   // 30 char per column
        };
        /* methods */
        OsdCore(uint32_t core_base_addr);
        ~OsdCore();
        void bypass(int by);
        void set_color(uint32_t fg_color, uint32_t bg_color);
        void wr_char(uint8_t x, uint8_t y, char ch, int reverse = 0);
        void clr_screen();
    private:
        uint32_t base_addr;
};

class FrameCore {
    public:
        enum {
            BYPASS_REG = 0xfffff
        };

        enum {
            HMAX = 320,
            VMAX = 240
        };

        FrameCore(uint32_t frame_base_addr);
        ~FrameCore();
        void wr_pix(int x, int y, int color);
        void clr_screen(int color);
        void plot_line(int x1, int y1, int x2, int y2, int color);
        void bypass(int by);
    private:
        uint32_t base_addr;
        void swap(int &a, int &b);
};

#endif // VGA_CORE_H