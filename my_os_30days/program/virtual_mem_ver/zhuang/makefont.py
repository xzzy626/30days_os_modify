def convert_hankaku(input_file, output_file):
    # 初始化hankaku数组
    hankaku = bytearray(4096)  # 256字符 × 16字节
    
    with open(input_file, 'r', encoding='utf-8') as f:  # 尝试日文编码
        lines = f.readlines()
    
    char_index = 0
    line_index = 0
    
    for line in lines:
        line = line.strip()
        
        # 跳过空行和注释
        if not line or line.startswith('#'):
            continue
            
        # 如果是字符标识行
        if line.startswith('char'):  # 可能是ASCII值或字符
            if char_index < 256:
                char_index += 1
                line_index = 0
            continue
            
        # 处理点阵数据行 (应该是8个字符)
        if len(line) == 8 and line_index < 16:
            byte_value = 0
            for i, pixel in enumerate(line):
                if pixel == '*':  # '*' 代表1
                    byte_value |= (1 << (7 - i))  # 从左到右对应高位到低位
                # '.' 代表0，不需要处理
            
            # 存储到数组中
            array_index = (char_index - 1) * 16 + line_index
            if array_index < 4096:
                hankaku[array_index] = byte_value
            
            line_index += 1
    
    # 写入二进制文件
    with open(output_file, 'wb') as f:
        f.write(hankaku)
    
    return hankaku


# 在 makefont.py 中添加验证代码
def verify_font_bin(bin_file):
    with open(bin_file, 'rb') as f:
        data = f.read()
    
    print(f"文件大小: {len(data)} 字节")
    
    # 检查几个关键字符
    test_chars = [ord('A'), ord('0'), ord('a')]
    
    for char_code in test_chars:
        start = char_code * 16
        end = start + 16
        char_data = data[start:end]
        
        print(f"\n字符 '{chr(char_code)}' (0x{char_code:02x}):")
        for i, byte in enumerate(char_data):
            print(f"  行 {i:2d}: {byte:08b} (0x{byte:02x})")

# 使用示例
hankaku_data = convert_hankaku('hankaku.txt', 'hankaku.bin')
#verify_font_bin('hankaku.bin')