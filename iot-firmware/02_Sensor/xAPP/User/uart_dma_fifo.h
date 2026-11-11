/**
  * @file    uart_dma_fifo.h
  * @brief   串口 DMA + 空闲中断 + 环形缓冲区（FIFO）模块
  *          用于接收 LoRa 模块透传过来的不定长数据
  * @note    对外功能接口声明，供其他文件调用串口FIFO接收相关函数
  */
#ifndef _UART_DMA_FIFO_H_
#define _UART_DMA_FIFO_H_

// 标准数据类型、布尔类型头文件依赖
#include <stdint.h>
#include <stdbool.h>

/**
  * @brief 初始化串口 DMA 空闲中断接收，并清空内部 FIFO
  * @note   需在系统HAL初始化完成后调用，启动串口DMA异步接收
  */
void uart_dma_fifo_init(void);

/**
  * @brief 从 FIFO 中读取一个字节（非阻塞）
  * @param byte 存储读取字节的指针，外部传入变量地址
  * @retval true  读取成功，byte 中数据有效
  * @retval false FIFO 为空，暂无可接收数据
  * @note   可在主循环轮询调用，不阻塞程序运行
  */
bool uart_dma_fifo_read_byte(uint8_t *byte);

/**
  * @brief 返回当前 FIFO 中待读取的字节数
  * @retval 待读字节数，可提前判断数据长度，批量读取
  * @note   配合读取接口使用，提升数据接收处理效率
  */
uint32_t uart_dma_fifo_available(void);

#endif
