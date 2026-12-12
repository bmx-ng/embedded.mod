/* SPDX-License-Identifier: Zlib */
#include <stdint.h>
#include <string.h>
#include "esp_rom_crc.h"

enum { W=400, H=240, ROW=50, PITCH=52, PERIOD=512 };
static int ridge[PERIOD], hill[PERIOD], bank[PERIOD], pine[PERIOD];
static const uint8_t distant[] = {122,107,114,90,81,97,70,87,107,99,116,104,81,93,110,119,122};
static const uint8_t middle[] = {149,145,141,140,145,154,160,159,153,145,138,135,138,145,152,153,149};
static const uint8_t ground[] = {199,201,202,206,207,203,198,197,195,196,198,201,200,197,195,196,199};

static int profile(const uint8_t *heights, int x) {
    int i=x/32, t=x%32;
    return (heights[i]*(32-t)+heights[i+1]*t)/32;
}

void sharp_scroll_art_init(void) {
    for (int x=0; x<PERIOD; ++x) {
        ridge[x]=profile(distant,x);
        hill[x]=profile(middle,x);
        bank[x]=profile(ground,x);
        int t=x%16, height=9+((x/16)*17%13);
        pine[x]=hill[x]-height+(t<8?8-t:t-8)*2;
    }
}

/* Hand-drawn cloud silhouette in two-pixel cells, transparent outside. */
static const char *const cloud[] = {
    "        ####        ", "      ##....##      ", "    ##........#     ",
    "  ##...........###  ", " #................# ", "#..................#",
    " ######......###### ", "       ######       "
};
static const char *const glider[] = {
    "           ##       ", "          #.#       ", "   #######..####    ",
    " ##.............### ", "#..#..#..#..#.....##", " #################  ",
    "     #      #       ", "      ######        "
};
static void stamp(uint8_t *p,int stride,int left,int top,const char *const *art) {
    for (int y=0;y<8;y++) for(int x=0;art[y][x];x++) {
        char shade=art[y][x];
        if (shade==' ') continue;
        for(int j=0;j<2;j++) for(int i=0;i<2;i++) {
            int sx=left+2*x+i, sy=top+2*y+j;
            if((unsigned)sx>=W || (unsigned)sy>=H) continue;
            uint8_t *v=&p[sy*stride+sx/8], mask=0x80u>>(sx&7);
            if(shade=='#') *v&=~mask; else *v|=mask;
        }
    }
}

void sharp_scroll_draw(uint8_t *p,int stride,int frame) {
    /* Pixel-aligned layers, world-anchored shading to avoid temporal dither. */
    uint32_t phase=(uint32_t)frame;
    for(int y=0;y<H;y++) {
        uint8_t *dst=p+y*stride;
        for(int byte=0;byte<ROW;byte++) {
            unsigned packed=0;
            for(int bit=0;bit<8;bit++) {
                int x=byte*8+bit, a=(x+phase/3)&511, b=(x+phase)&511, c=(x+phase*3)&511;
                int white=1;
                if(y>=ridge[a]) {
                    int depth=y-ridge[a];
                    white=depth>0 && (depth<5+(a/3)%5 || ((a+2*y)&7)!=0);
                }
                if(y>=pine[b] && y>=hill[b]-24)
                    white=0;
                if(y>=hill[b]) {
                    int depth=y-hill[b];
                    int grass=(b + (y/9)*23)%41;
                    white=depth>1 && (depth>5 || ((b+y)&3)!=0);
                    if ((y%9==0 && grass<4) || (y%9==8 && grass==1)) white=0;
                }
                /* Near fence posts and two rails follow the bank. */
                int fence=bank[c]-y;
                if(fence>=0 && ((fence<14 && c%32<3) || fence==9 || fence==5))
                    white=0;
                if(y>=bank[c]) {
                    int depth=y-bank[c];
                    white=depth==1 || depth==2 || (depth>7 && ((c+2*y)%37<4) && (y%7==0));
                }
                packed=(packed<<1)|white;
            }
            dst[byte]=(uint8_t)packed;
        }
    }
    static const char *const cabin[] = {
        "       ##   # ", "      ####  # ", "     ###### # ", "    ######### ",
        "   ###########", "    #..#....# ", "    #..#.#..# ", "    ######### "
    };
    for(int k=0;k<2;k++) {
        int world=80+256*k;
        int x=(int)(((unsigned)world-phase+40)&511)-40;
        stamp(p,stride,x,hill[world]+2,cabin);
    }
    for(int k=0;k<4;k++) {
        int x=(int)((k*131u-phase/5)&511)-60;
        stamp(p,stride,x,22+(k*17)%43,cloud);
    }
    stamp(p,stride,105+(int)((phase/3)%24),72+(int)(phase%24<12?phase%24:23-phase%24)/3,glider);
}

uint32_t sharp_scroll_hash(const uint8_t *p,int stride) {
    uint32_t crc=0;
    for(int y=0;y<H;y++) crc=esp_rom_crc32_le(crc,p+y*stride,ROW);
    return crc;
}
