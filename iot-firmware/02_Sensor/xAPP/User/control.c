#include "control.h"

/**
 * @brief  ���ȿ��ؿ���
 * @param  on��1 �������ȣ�0 �رշ���
 * @note   ���ݶ���ĸߵ͵�ƽ��������GPIO����
 */
void control_fan(uint8_t on) {
    HAL_GPIO_WritePin(FAN_GPIO_PORT, FAN_GPIO_PIN, on ? FAN_ON_LEVEL : FAN_OFF_LEVEL);
}

/**
 * @brief  ˮ�ÿ��ؿ���
 * @param  on��1 ����ˮ�ã�0 �ر�ˮ��
 * @note   �����Ӧ��ƽ����ˮ�ü̵���/������·
 */
void control_pump(uint8_t on) {
    HAL_GPIO_WritePin(PUMP_GPIO_PORT, PUMP_GPIO_PIN, on ? PUMP_ON_LEVEL : PUMP_OFF_LEVEL);
}

/**
 * @brief  LED�ƿ��ؿ���
 * @param  on��1 ���ƣ�0 �ص�
 * @param  brightness�����Ȳ�������ǰ���װ汾��δ���ã�
 * @note   Ԥ�����Ȳ����ӿڣ���������չPWM����
 */
void control_led(uint8_t on, uint8_t brightness) {
    (void)brightness;   /* ��ʵ�֣������ݺ��� */
    HAL_GPIO_WritePin(LED_GPIO_PORT, LED_GPIO_PIN, on ? LED_ON_LEVEL : LED_OFF_LEVEL);
}

/**
 * @brief  ���������ؿ���
 * @param  on��1 ����0 ��
 * @note   ���ݶ���ĸߵ͵�ƽ����BEEP����
 */
void control_beep(uint8_t on)
{
	HAL_GPIO_WritePin(BEEP_GPIO_PORT, BEEP_GPIO_PIN, on ? BEEP_ON_LEVEL : BEEP_OFF_LEVEL);
}

// control.c
#include "aht30.h"
#include "bh1750.h"

extern I2C_HandleTypeDef hi2c1; // CubeMX ���ɵ� I2C1 ���
static uint8_t sensor_initialized = 0; // ��������ʼ��״̬��־

// ��ʼ�����д������ĺ���
void Sensors_Init(void)
{
	if (AHT30_Init(&hi2c1) != HAL_OK) {
		printf("AHT30 Init Failed!\r\n");
		return;
	}

	if (BH1750_Init(&hi2c1) != HAL_OK) {
		printf("BH1750 Init Failed!\r\n");
		return;
	}

	sensor_initialized = 1;
	printf("Sensor Initialized Successfully!\r\n");
}


uint8_t get_sensor_data(uint16_t *temp, uint16_t *humi, uint16_t *light)
{
    uint16_t t = 0, h = 0, l = 0;
    if (!sensor_initialized) Sensors_Init();
    if (!sensor_initialized) return 0;
    if (AHT30_Read(&hi2c1, &t, &h) != HAL_OK ||
        BH1750_ReadLight(&hi2c1, &l) != HAL_OK) {
        sensor_initialized = 0;
        printf("[SENSOR] Read failed; no telemetry published\r\n");
        return 0;
    }
    if ((int16_t)t < -500 || (int16_t)t > 1000 || h > 1000) return 0;
    *temp = t; *humi = h; *light = l;
    return 1;
}

