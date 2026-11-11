/**
  * @file    uart_dma_fifo.h
  * @brief   串口DMA+空闲中断+环形FIFO 对外函数声明
  * @note    为 USART2 和 USART3 提供独立的FIFO读写接口
  *          USART2 挂载 LoRa 模块，USART3 挂载 ESP8266 模块
  *          上层业务可直接调用接口读取串口FIFO数据，无需操作底层DMA和中断
  */
#ifndef _UART_DMA_FIFO_H_
#define _UART_DMA_FIFO_H_

// 引入标准数据类型与布尔类型定义
#include <stdint.h>
#include <stdbool.h>

/* ==================== USART2 接口 (连接 LoRa 模块) ==================== */
/**
 * @brief  USART2 DMA FIFO 初始化
 * @param  无
 * @retval 无
 * @note   初始化环形缓冲区、开启DMA空闲中断接收
 */
void uart2_dma_fifo_init(void);

/**
 * @brief  从USART2 FIFO中读取单个字节
 * @param  byte  存储读取字节的变量指针
 * @retval true  读取成功
 *         false FIFO为空，无数据可读
 */
bool uart2_fifo_read_byte(uint8_t *byte);

/**
 * @brief  获取USART2 FIFO当前有效可读取字节数
 * @retval 当前FIFO缓存数据个数
 */
uint32_t uart2_fifo_available(void);

/* ==================== USART3 接口 (连接 ESP8266 模块) ==================== */
/**
 * @brief  USART3 DMA FIFO 初始化
 * @param  无
 * @retval 无
 * @note   初始化环形缓冲区、开启DMA空闲中断接收
 */
void uart3_dma_fifo_init(void);

/**
 * @brief  从USART3 FIFO中读取单个字节
 * @param  byte  存储读取字节的变量指针
 * @retval true  读取成功
 *         false FIFO为空，无数据可读
 */
bool uart3_fifo_read_byte(uint8_t *byte);

/**
 * @brief  获取USART3 FIFO当前有效可读取字节数
 * @retval 当前FIFO缓存数据个数
 */
uint32_t uart3_fifo_available(void);

#endif
