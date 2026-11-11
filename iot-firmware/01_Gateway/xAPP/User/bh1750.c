// bh1750.c
#include "bh1750.h"

static I2C_HandleTypeDef *bh1750_hi2c; // 存储 I2C 句柄

// 向 BH1750 发送单字节命令
static HAL_StatusTypeDef BH1750_SendCmd(uint8_t cmd)
{
	return HAL_I2C_Master_Transmit(bh1750_hi2c, BH1750_ADDR_WRITE, &cmd, 1, 0xFFFF);
}

// 初始化 BH1750
HAL_StatusTypeDef BH1750_Init(I2C_HandleTypeDef *hi2c)
{
	bh1750_hi2c = hi2c;
	HAL_StatusTypeDef ret;

	// 1. 上电
	ret = BH1750_SendCmd(BH1750_MODE_POWER_ON);

	if (ret != HAL_OK) return ret;

	// 2. 连续高分辨率测量模式初始化[reference:3]
	ret = BH1750_SendCmd(BH1750_MODE_CONT_H_RES_MODE);
	return ret;
}

// 读取一次光照强度
HAL_StatusTypeDef BH1750_ReadLight(I2C_HandleTypeDef *hi2c, uint16_t *light)
{
	bh1750_hi2c = hi2c;
	uint8_t read_buffer[2] = {0};

	// 读取 2 字节数据
	if (BH1750_SendCmd(BH1750_MODE_CONT_H_RES_MODE) != HAL_OK) return HAL_ERROR;

	HAL_Delay(180); // 等待测量完成，手册典型值120ms[reference:4]+ 余量

	if (HAL_I2C_Master_Receive(bh1750_hi2c, BH1750_ADDR_READ, read_buffer, 2, 0xFFFF) != HAL_OK) {
		return HAL_ERROR;
	}

	// 数据转换: 将高8位和低8位合并，除以1.2得到Lux值
	uint16_t raw_light = (read_buffer[0] << 8) | read_buffer[1];
	*light = (uint16_t)((float)raw_light / 1.2f);
	return HAL_OK;
}
