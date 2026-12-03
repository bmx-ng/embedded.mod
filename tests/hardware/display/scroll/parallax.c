/* SPDX-License-Identifier: Zlib
 * P4-NANO benchmark only. Full-screen Sharp DMA: the first two wire bytes
 * are hardware command/address phases. Each 52-byte DMA row is 50 pixels
 * bytes, a zero trailer, and the next row address (zero on the last row).
 */
#include <stdint.h>
#include <string.h>
#include "freertos/FreeRTOS.h"
#include "driver/spi_master.h"
#include "esp_heap_caps.h"
#include "esp_timer.h"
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
int sharp_scroll_runs(const uint8_t *p,const uint8_t *previous,int *tops,int *heights) {
    int n=0;
    for(int y=0;y<H;y++) {
        if(!memcmp(p+y*ROW,previous+y*ROW,ROW)) continue;
        if(n && tops[n-1]+heights[n-1]==y) heights[n-1]++;
        else { tops[n]=y; heights[n++]=1; }
    }
    return n;
}

static spi_device_handle_t dev;
static uint8_t *slots[2];
static uint8_t *delta_packet;
static spi_transaction_t transfer;
static int pending, vcom;
static int64_t last_vcom;

int sharp_scroll_close(void) {
    if(pending) return 0;
    if(dev && spi_bus_remove_device(dev)!=ESP_OK) return 0;
    dev=NULL;
    for(int i=0;i<2;i++) {heap_caps_free(slots[i]);slots[i]=NULL;}
    heap_caps_free(delta_packet);
    delta_packet=NULL;
    return spi_bus_free(SPI2_HOST)==ESP_OK;
}
int sharp_scroll_open(int hz,int buffers,int diff) {
    if(dev || (diff && buffers!=2) || hz<2000000 || hz>4000000 || (buffers!=1 && buffers!=2)) return 0;
    spi_bus_config_t bus={.mosi_io_num=21,.miso_io_num=-1,.sclk_io_num=20,.quadwp_io_num=-1,.quadhd_io_num=-1,
        .data4_io_num=-1,.data5_io_num=-1,.data6_io_num=-1,.data7_io_num=-1,.max_transfer_sz=PITCH*H};
    if(spi_bus_initialize(SPI2_HOST,&bus,SPI_DMA_CH_AUTO)!=ESP_OK) return 0;
    spi_device_interface_config_t device={.command_bits=8,.address_bits=8,.mode=0,.clock_speed_hz=hz,
        .spics_io_num=22,.flags=SPI_DEVICE_POSITIVE_CS|SPI_DEVICE_HALFDUPLEX,.queue_size=1,
        .cs_ena_pretrans=(hz*3+999999)/1000000,.cs_ena_posttrans=(hz+999999)/1000000};
    if(spi_bus_add_device(SPI2_HOST,&device,&dev)!=ESP_OK) { sharp_scroll_close();return 0; }
    for(int i=0;i<buffers;i++) {
        slots[i]=spi_bus_dma_memory_alloc(SPI2_HOST,PITCH*H,MALLOC_CAP_INTERNAL);
        if(!slots[i]) {sharp_scroll_close();return 0;}
    }
    if(diff) {
        delta_packet=spi_bus_dma_memory_alloc(SPI2_HOST,PITCH*H,MALLOC_CAP_INTERNAL);
        if(!delta_packet) {sharp_scroll_close();return 0;}
    }
    int khz=0;
    if(spi_device_get_actual_freq(dev,&khz)!=ESP_OK) {sharp_scroll_close();return 0;}
    return khz*1000;
}
uint8_t *sharp_scroll_slot(int i) {return (unsigned)i<2?slots[i]:NULL;}
static uint8_t row_address(int row) {
    uint8_t addr=row+1;
    addr=((addr&0x55)<<1)|((addr>>1)&0x55);
    addr=((addr&0x33)<<2)|((addr>>2)&0x33);
    return (addr<<4)|(addr>>4);
}

/* Command/address phases supply the first row header. Each following header
 * replaces the second trailing zero of the previous row in the DMA payload. */
static int pack(uint8_t *dst,const uint8_t *current,const uint8_t *previous,uint8_t *first) {
    int length=0;
    *first=0;
    for(int y=0;y<H;y++) {
        const uint8_t *row=current+y*PITCH;
        if(previous && !memcmp(row,previous+y*PITCH,ROW)) continue;
        if(length) dst[length-1]=row_address(y);
        else *first=row_address(y);
        if(previous) memcpy(dst+length,row,ROW);
        dst[length+ROW]=0;
        dst[length+ROW+1]=0;
        length+=PITCH;
    }
    return length;
}

int sharp_scroll_start(int i,int diff) {
    uint8_t *p=sharp_scroll_slot(i);
    if(!p || !dev || pending || (diff && !delta_packet)) return 0;
    uint8_t first;
    uint8_t *wire=diff?delta_packet:p;
    int length=pack(wire,p,diff?slots[1-i]:NULL,&first);
    int64_t now=esp_timer_get_time();
    int toggle=now-last_vcom>=500000;
    transfer=(spi_transaction_t){.cmd=(length?0x80:0)|((vcom^toggle)<<6),.addr=first,.length=length*8,
        .tx_buffer=length?wire:NULL,.flags=SPI_TRANS_DMA_BUFFER_ALIGN_MANUAL};
    if(spi_device_queue_trans(dev,&transfer,portMAX_DELAY)!=ESP_OK) return 0;
    pending=1;
    if(toggle) {vcom^=1;last_vcom=now;}
    return length+2;
}
int sharp_scroll_finish(void) {
    spi_transaction_t *result=NULL;
    if(!pending || spi_device_get_trans_result(dev,&result,portMAX_DELAY)!=ESP_OK) return 0;
    pending=0;
    return result==&transfer;
}
