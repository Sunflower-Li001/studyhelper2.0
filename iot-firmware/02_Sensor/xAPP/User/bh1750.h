// bh1750.h
#ifndef __BH1750_H
#define __BH1750_H

#include "main.h"

// BH1750 的 I2C 器件地址 (7位)
#define BH1750_ADDR_WRITE    0x46
#define BH1750_ADDR_READ     0x47

// BH1750 工作模式命令列表[reference:2]
#define BH1750_MODE_POWER_DOWN         0x00
#define BH1750_MODE_POWER_ON           0x01
#define BH1750_MODE_RESET              0x07
#define BH1750_MODE_CONT_H_RES_MODE    0x10 // 连续高分辨率模式 (1lx, 120ms)

/**
  * @brief 初始化 BH1750 传感器
  * @param hi2c I2C 句柄指针
  * @retval HAL_OK 成功，否则失败
  */
HAL_StatusTypeDef BH1750_Init(I2C_HandleTypeDef *hi2c);

/**
  * @brief 读取一次光照强度
  * @param hi2c   I2C 句柄指针
  * @param light  光照强度输出指针 (单位: Lux)
  * @retval HAL_OK 成功，否则失败
  */
HAL_StatusTypeDef BH1750_ReadLight(I2C_HandleTypeDef *hi2c, uint16_t *light);

#endif