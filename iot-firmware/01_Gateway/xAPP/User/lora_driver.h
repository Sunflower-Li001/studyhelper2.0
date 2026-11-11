/**
  * @file    lora_driver.h
  * @brief   LoRa 模块 A39C-T400A22D1a 驱动（仅透传模式）
  * @note    模块配置为透明传输，不进行任何地址或信道过滤，
  *          所有数据通过串口原样收发，地址识别由上层协议完成。
  */
#ifndef _LORA_DRIVER_H_
#define _LORA_DRIVER_H_

#include <stdint.h>
#include <stdbool.h>

/* 硬件连接引脚 */
#define LORA_AUX_PORT      GPIOA
#define LORA_AUX_PIN       GPIO_PIN_0   /* 输入，检测模块状态 */
#define LORA_MDO_PORT      GPIOA
#define LORA_MDO_PIN       GPIO_PIN_11   /* 输出，MD0 */
#define LORA_MD1_PORT      GPIOA
#define LORA_MD1_PIN       GPIO_PIN_12   /* 输出，MD1 */

/* 工作模式枚举 */
typedef enum {
	LORA_MODE_CONFIG = 0,   /* 配置模式 (MD0=0, MD1=0) */
	LORA_MODE_NORMAL = 1,   /* 一般工作模式 (MD0=1, MD1=0) */
	LORA_MODE_SLEEP  = 2    /* 休眠模式 (MD0=1, MD1=1) */
} LoraMode_t;

/* 默认无线参数（透明传输只需信道一致） */
#define LORA_DEFAULT_CHANNEL   23    /* 433MHz */
#define LORA_DEFAULT_POWER     3     /* 22dBm */
#define LORA_DEFAULT_SPEED     2     /* 4.8kbps */

void lora_init(void);
void lora_set_mode(LoraMode_t mode);
bool lora_is_ready(void);
bool lora_config(void);   /* 配置模块为透明传输模式，使用默认信道/功率/空速 */
bool lora_send_transparent(uint8_t *data, uint16_t len);  /* 透传发送 */

#endif
