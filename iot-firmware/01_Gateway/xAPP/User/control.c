#include "control.h"

/**
 * @brief  蜂鸣器开关控制
 * @param  on：1 开，0 关
 * @note   根据定义的高低电平驱动BEEP引脚
 */
void control_beep(uint8_t on)
{
	HAL_GPIO_WritePin(BEEP_GPIO_PORT, BEEP_GPIO_PIN, on ? BEEP_ON_LEVEL : BEEP_OFF_LEVEL);
}

