#ifndef __AHT30_H
#define __AHT30_H

#include "main.h"

// 根据您提供的实际地址：7位地址 0x44
#define AHT30_ADDR         0x38

// 命令字节
#define AHT30_CMD_INIT     0xBE   // 初始化 (0xBE,0x08,0x00)
#define AHT30_CMD_MEASURE  0xAC   // 测量 (0xAC,0x33,0x00)
#define AHT30_CMD_RESET    0xBA   // 软复位

HAL_StatusTypeDef AHT30_Init(I2C_HandleTypeDef *hi2c);
HAL_StatusTypeDef AHT30_Read(I2C_HandleTypeDef *hi2c, uint16_t *temp, uint16_t *humi);

#endif