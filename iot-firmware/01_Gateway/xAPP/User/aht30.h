// aht30.h
#ifndef __AHT30_H
#define __AHT30_H

#include "main.h"

/**
  * @brief 初始化 AHT30 传感器
  * @param hi2c I2C 句柄指针
  * @retval HAL_OK 成功，否则失败
  */
HAL_StatusTypeDef AHT30_Init(I2C_HandleTypeDef *hi2c);

/**
  * @brief 从 AHT30 读取温湿度数据
  * @param hi2c      I2C 句柄指针
  * @param temp      温度输出指针 (单位: 0.1°C, 如 253 代表 25.3°C)
  * @param humi      湿度输出指针 (单位: 0.1%RH, 如 600 代表 60.0%RH)
  * @retval HAL_OK 成功，否则失败
  */
HAL_StatusTypeDef AHT30_Read(I2C_HandleTypeDef *hi2c, uint16_t *temp, uint16_t *humi);

#endif