#ifndef HEADER_TYPES_H
#define HEADER_TYPES_H
void* memcpy(void* dest, const void* src, unsigned int n);

int strlen(const char* str);

int strcmp(const char *s1, const char *s2);
int strncmp(const char *s1, const char *s2, int n);
int sprintf(char* buf, const char* fmt, ...);
int memcmp(const void *s1, const void *s2, unsigned int n);

int my_strtol(char *nptr, char **endptr, int base);


int rand(void);
void srand(unsigned int seed);

// 头文件的内容

#endif // HEADER_FILE_NAME_H