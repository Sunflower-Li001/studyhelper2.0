/**
  * @file    control.h
  * @brief   硬件控制（风扇、水泵、LED）和传感器读取
  * @details 定义外设GPIO引脚、有效控制电平，声明硬件控制与传感器数据读取接口
  */
#ifndef _CONTROL_H_
#define _CONTROL_H_

// 标准整数类型定义
#include <stdint.h>
// STM32 HAL库基础定义、GPIO端口与引脚宏定义
#include "main.h"

/* 引脚定义（请根据实际硬件修改） */
/**
 * @brief 风扇外设GPIO配置
 * @note 可自行修改端口、引脚、高低有效电平
 */
#define FAN_GPIO_PORT      GPIOC
#define FAN_GPIO_PIN       GPIO_PIN_13
#define FAN_ON_LEVEL       GPIO_PIN_RESET   /* 低电平开启 */
#define FAN_OFF_LEVEL      GPIO_PIN_SET

/**
 * @brief 水泵外设GPIO配置
 * @note 高电平为开启，低电平为关闭
 */
#define PUMP_GPIO_PORT     GPIOC
#define PUMP_GPIO_PIN      GPIO_PIN_14
#define PUMP_ON_LEVEL      GPIO_PIN_SET
#define PUMP_OFF_LEVEL     GPIO_PIN_RESET

/**
 * @brief LED指示灯GPIO配置
 * @note 高电平点亮，低电平熄灭
 */
#define LED_GPIO_PORT      GPIOB
#define LED_GPIO_PIN       GPIO_PIN_5
#define LED_ON_LEVEL       GPIO_PIN_SET
#define LED_OFF_LEVEL      GPIO_PIN_RESET

/**
 * @brief 有源蜂鸣器GPIO配置
 * @note 高电平鸣叫，低电平关闭
 */
#define BEEP_GPIO_PORT      GPIOB
#define BEEP_GPIO_PIN       GPIO_PIN_5
#define BEEP_ON_LEVEL       GPIO_PIN_SET
#define BEEP_OFF_LEVEL      GPIO_PIN_RESET

/**
 * @brief 风扇开关控制函数
 * @param on 控制状态：1开启风扇，0关闭风扇
 */
void control_fan(uint8_t on);

/**
 * @brief 水泵开关控制函数
 * @param on 控制状态：1开启水泵，0关闭水泵
 */
void control_pump(uint8_t on);

/**
 * @brief LED灯光控制函数
 * @param on 灯开关状态：1点亮，0熄灭
 * @param brightness 亮度参数，预留后续PWM调光扩展使用
 */
void control_led(uint8_t on, uint8_t brightness);

void control_beep(uint8_t on);

/**
 * @brief 获取环境传感器温湿度、光照数据
 * @param temp  输出温度值，放大10倍存储
 * @param humi  输出湿度值，放大10倍存储
 * @param light 输出光照强度，单位Lux
 */
void get_sensor_data(uint16_t *temp, uint16_t *humi, uint16_t *light);

#endif
