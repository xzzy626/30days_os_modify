int strcmp(const char *s1, const char *s2) ;
int strncmp(const char *s1, const char *s2,int n);
int sprintf(char* buf, const char* fmt, ...) ;

int strlen(const char* str);
int memcmp(const void *s1, const void *s2, unsigned int n);

int strtol(char *nptr, char **endptr, int base);


void* memcpy(void* dest, const void* src, unsigned int n);

void* memcpy(void* dest, const void* src, unsigned int n) {
    // 检查空指针
    if ( !(int)dest || !(int)src) {
        return dest;
    }
    
    // 保存原始目标地址，用于返回值
    void* original_dest = dest;
    
    // 将void*转换为char*以便按字节操作
    char* d = (char*)dest;
    const char* s = (const char*)src;
    
    // 逐字节复制
    for (unsigned int i = 0; i < n; i++) {
        d[i] = s[i];
    }
    
    return original_dest;
}

/**
 * 简化版 strtol 实现
 * 不包含错误处理，不依赖任何头文件
 */
int strtol(char *nptr, char **endptr, int base)
{
    const char *s = nptr;
    long result = 0;
    int sign = 1;
    int c;
    
    // 1. 跳过前导空白字符
    while (*s == ' ' || *s == '\t' || *s == '\n' || 
           *s == '\r' || *s == '\f' || *s == '\v') {
        s++;
    }
    
    // 2. 处理可选的正负号
    if (*s == '-') {
        sign = -1;
        s++;
    } else if (*s == '+') {
        s++;
    }
    
    // 3. 处理基数 (base = 0 表示自动检测)
    if (base == 0) {
        if (*s == '0') {
            if (s[1] == 'x' || s[1] == 'X') {
                base = 16;
                s += 2;  // 跳过 "0x"
            } else {
                base = 8;
                s++;    // 跳过 "0"
            }
        } else {
            base = 10;
        }
    }
    
    // 如果是16进制且以"0x"或"0X"开头，跳过前缀
    if (base == 16) {
        if (*s == '0' && (s[1] == 'x' || s[1] == 'X')) {
            s += 2;
        }
    }
    
    // 4. 转换主循环
    while (*s) {
        c = *s;
        int digit;
        
        // 将字符转换为数字值
        if (c >= '0' && c <= '9') {
            digit = c - '0';
        } else if (c >= 'A' && c <= 'Z') {
            digit = c - 'A' + 10;
        } else if (c >= 'a' && c <= 'z') {
            digit = c - 'a' + 10;
        } else {
            break;  // 无效字符，结束转换
        }
        
        // 检查数字是否在有效范围内
        if (digit >= base) {
            break;
        }
        
        // 累加结果（注意：这里没有溢出检查）
        result = result * base + digit;
        s++;
    }
    
    // 5. 设置 endptr（如果提供了）
    if (endptr) {
        *endptr = (char *)(s == nptr ? nptr : s);
    }
    
    // 6. 应用符号并返回
    return sign * result;
}

int memcmp(const void *s1, const void *s2, unsigned int n)
{
    const unsigned char *p1 = s1;
    const unsigned char *p2 = s2;
    
    for (unsigned int i = 0; i < n; i++) {
        if (p1[i] != p2[i]) {
            return (int)(p1[i] - p2[i]);
        }
    }
    
    return 0;
}

// 辅助函数：整数转字符串（支持不同进制和大小写）
static void itoa(int value, char* str, int base, int uppercase) {
    char* ptr = str;
    char* ptr1;
    char tmp_char;
    int tmp_value;
    int is_negative = 0;
    const char* digits = uppercase ? "0123456789ABCDEF" : "0123456789abcdef";

    // 处理负数（十进制情况下）
    if (base == 10 && value < 0) {
        *ptr++ = '-';
        str++;
        value = -value;
        is_negative = 1;
    }

    // 处理0的特殊情况
    if (value == 0) {
        *ptr++ = '0';
        *ptr = '\0';
        return;
    }

    // 转换数字（逆序）
    ptr1 = ptr;
    while (value != 0) {
        tmp_value = value;
        value /= base;
        *ptr1++ = digits[tmp_value - value * base];
    }

    // 添加字符串结束符
    *ptr1-- = '\0';

    // 反转字符串
    while (ptr < ptr1) {
        tmp_char = *ptr;
        *ptr++ = *ptr1;
        *ptr1-- = tmp_char;
    }
}

// 辅助函数：计算整数位数
static int count_digits(int value, int base) {
    int count = 0;
    
    if (value == 0) return 1;
    
    if (value < 0 && base == 10) {
        value = -value;
        count++; // 负号
    }
    
    while (value != 0) {
        value /= base;
        count++;
    }
    
    return count;
}

// 辅助函数：字符串长度
int strlen(const char* str) {
    int len = 0;
    while (str[len]) len++;
    return len;
}

// 辅助函数：字符串复制
static void strcpy(char* dst, const char* src) {
    while ((*dst++ = *src++));
}

int strcmp(const char *s1, const char *s2) {
    int i;
    for (i = 0; s1[i] == s2[i]; i++) {
        if (s1[i] == '\0')
            return 0;
    }
    return s1[i] - s2[i];
}

int strncmp(const char *s1, const char *s2,int n) {
    int i;
    for (i = 0; (i<n)&&(s1[i] == s2[i]); i++) {
        if (s1[i] == '\0')
            return 0;
    }
	if(i==n)
		return 0;
    return s1[i] - s2[i];
}

// 增强的 sprintf 实现（支持 %s, %d, %x, %X, %c）
int sprintf(char* buf, const char* fmt, ...) {
    char* buf_ptr = buf;
    const char* fmt_ptr = fmt;
    
    // 获取可变参数
    int* arg_ptr = (int*)(&fmt + 1);
    
    while (*fmt_ptr) {
        if (*fmt_ptr != '%') {
            *buf_ptr++ = *fmt_ptr++;
            continue;
        }
        
        fmt_ptr++; // 跳过 '%'
        
        // 处理格式标志
        int width = 0;
        int zero_pad = 0;
        int left_align = 0;
        
        // 解析标志
        while (1) {
            if (*fmt_ptr == '0') {
                zero_pad = 1;
                fmt_ptr++;
            } else if (*fmt_ptr == '-') {
                left_align = 1;
                fmt_ptr++;
            } else {
                break;
            }
        }
        
        // 解析宽度
        while (*fmt_ptr >= '0' && *fmt_ptr <= '9') {
            width = width * 10 + (*fmt_ptr - '0');
            fmt_ptr++;
        }
        
        switch (*fmt_ptr) {
            case 's': {
                // 字符串
                char* str = (char*)*arg_ptr++;
                int len = 0;
                char* temp = str;
                while (*temp++) len++;
                
                // 处理对齐和填充
                if (!left_align && width > len) {
                    for (int i = 0; i < width - len; i++) {
                        *buf_ptr++ = ' ';
                    }
                }
                
                while (*str) {
                    *buf_ptr++ = *str++;
                }
                
                if (left_align && width > len) {
                    for (int i = 0; i < width - len; i++) {
                        *buf_ptr++ = ' ';
                    }
                }
                
                fmt_ptr++;
                break;
            }
            
            case 'd': {
                // 整数
                int value = *arg_ptr++;
                char num_buf[32];
                char* num_ptr = num_buf;
                int is_negative = 0;
                int len = 0;
                
                // 处理负数
                if (value < 0) {
                    is_negative = 1;
                    value = -value;
                }
                
                // 转换为字符串（逆序）
                do {
                    num_buf[len++] = '0' + (value % 10);
                    value /= 10;
                } while (value > 0);
                
                // 添加负号
                if (is_negative) {
                    num_buf[len++] = '-';
                }
                
                // 计算实际长度
                int total_len = len;
                if (width > total_len) {
                    total_len = width;
                }
                
                // 反转字符串
                for (int i = 0; i < len / 2; i++) {
                    char temp = num_buf[i];
                    num_buf[i] = num_buf[len - 1 - i];
                    num_buf[len - 1 - i] = temp;
                }
                num_buf[len] = '\0';
                
                // 处理对齐和填充
                if (!left_align) {
                    for (int i = 0; i < total_len - len; i++) {
                        *buf_ptr++ = (zero_pad && !is_negative) ? '0' : ' ';
                    }
                }
                
                // 复制数字
                num_ptr = num_buf;
                while (*num_ptr) {
                    *buf_ptr++ = *num_ptr++;
                }
                
                if (left_align) {
                    for (int i = 0; i < total_len - len; i++) {
                        *buf_ptr++ = ' ';
                    }
                }
                
                fmt_ptr++;
                break;
            }
            
            case 'x':
            case 'X': {
                // 十六进制（小写或大写）
                unsigned int value = (unsigned int)*arg_ptr++;
                char num_buf[32];
                int len = 0;
                int uppercase = (*fmt_ptr == 'X'); // 判断是否大写
                const char* hex_digits = uppercase ? "0123456789ABCDEF" : "0123456789abcdef";
                
                // 转换为十六进制字符串（逆序）
                do {
                    num_buf[len++] = hex_digits[value & 0xF];
                    value >>= 4;
                } while (value > 0);
                
                // 可选：添加 "0x" 前缀
                if (width == 0) { // 如果没有指定宽度，添加前缀
                    num_buf[len++] = 'x';
                    num_buf[len++] = '0';
                }
                
                // 反转字符串
                for (int i = 0; i < len / 2; i++) {
                    char temp = num_buf[i];
                    num_buf[i] = num_buf[len - 1 - i];
                    num_buf[len - 1 - i] = temp;
                }
                num_buf[len] = '\0';
                
                // 处理宽度和对齐
                if (!left_align && width > len) {
                    for (int i = 0; i < width - len; i++) {
                        *buf_ptr++ = zero_pad ? '0' : ' ';
                    }
                }
                
                // 复制到输出缓冲区
                char* num_ptr = num_buf;
                while (*num_ptr) {
                    *buf_ptr++ = *num_ptr++;
                }
                
                if (left_align && width > len) {
                    for (int i = 0; i < width - len; i++) {
                        *buf_ptr++ = ' ';
                    }
                }
                
                fmt_ptr++;
                break;
            }
            
            case 'c': {
                // 字符
                char c = (char)*arg_ptr++;
                *buf_ptr++ = c;
                fmt_ptr++;
                break;
            }
            
            case '%': {
                // 转义的 %
                *buf_ptr++ = '%';
                fmt_ptr++;
                break;
            }
            
            default: {
                // 未知格式，直接复制
                *buf_ptr++ = '%';
                *buf_ptr++ = *fmt_ptr++;
                break;
            }
        }
    }
    
    *buf_ptr = '\0';
    return buf_ptr - buf;
}