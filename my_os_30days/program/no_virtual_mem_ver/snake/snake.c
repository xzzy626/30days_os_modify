#include "apilib.h"
#include "types.h"

// 定义常量
#define WIDTH 30      // 游戏区域宽度（格子数）
#define HEIGHT 20     // 游戏区域高度（格子数）
#define CELL_SIZE 10  // 每个格子大小（像素）
#define WIN_WIDTH (WIDTH * CELL_SIZE)
#define WIN_HEIGHT (HEIGHT * CELL_SIZE + 50)  // 增加25像素给标题栏

#define TITLEBAR_HEIGHT 50  // 标题栏高度
#define GAME_AREA_Y TITLEBAR_HEIGHT  // 游戏区域起始Y坐标

#define TITLEBAR_HEIGHT1 25


// 方向定义
#define DIR_RIGHT 0
#define DIR_DOWN 1
#define DIR_LEFT 2
#define DIR_UP 3

// 颜色定义
#define COLOR_BG 15      // 白色背景
#define COLOR_SNAKE 0    // 黑色蛇身
#define COLOR_FOOD 9     // 红色食物
#define COLOR_TEXT 0     // 黑色文字


#define MOVE_INTERVAL 20
#define TIMER_TIME 5

// 蛇结构体
struct Snake {
    int x[100];  // 蛇身x坐标
    int y[100];  // 蛇身y坐标
    int length;  // 蛇长度
    int dir;     // 当前方向
};

struct Snake snake;
int food_x, food_y;
int game_over = 0;
int score = 0;
int win;          // 窗口句柄
int timer;        // 计时器句柄
int speed = 200;  // 蛇移动速度（毫秒）
int tick_counter = 0; // 计时器计数（每50ms加1）
int move_interval = MOVE_INTERVAL; // 蛇移动间隔（4*50ms=200ms）

int key_change_snake = 0;  //此时是否应该改变蛇身

// 将游戏坐标转换为窗口坐标
#define GAME_TO_WIN_X(x) ((x) * CELL_SIZE)
#define GAME_TO_WIN_Y(y) ((y) * CELL_SIZE + TITLEBAR_HEIGHT)

// 绘制一个格子
void draw_cell(int win, int x, int y, int color) {
    int win_x = GAME_TO_WIN_X(x);
    int win_y = GAME_TO_WIN_Y(y);
    
    api_boxfilwin(win, win_x, win_y, 
                  win_x + CELL_SIZE - 1, win_y + CELL_SIZE - 1, color);
}


int old_x,old_y;

// 初始化游戏
void init_game() {
	
	key_change_snake=0;
	
    // 初始化蛇
    snake.length = 3;
    snake.dir = DIR_RIGHT;
	
	speed = 200;
    
    // 蛇的初始位置在中间
    for (int i = 0; i < snake.length; i++) {
        snake.x[i] = WIDTH / 2 - i;
        snake.y[i] = HEIGHT / 2;
    }
    
	old_x = snake.x[snake.length-1];
	old_y = snake.y[snake.length-1];
	
    // 生成第一个食物
    generate_food();
    
    score = 0;
    game_over = 0;
    tick_counter = 0;


	api_boxfilwin(win, 0, 25, 
			  299, 50, 13);

			  
	char score_str[20];
	sprintf(score_str, "Score: %05d", score);
	api_putstrwin(win, 5, TITLEBAR_HEIGHT1 + 5, COLOR_TEXT, 12, score_str);
	
	// 绘制速度信息
	char speed_str[30];
	sprintf(speed_str, "Speed: %06d", speed);
	api_putstrwin(win, WIN_WIDTH - 120, TITLEBAR_HEIGHT1 + 5, COLOR_TEXT, 13, speed_str);
	
	
	//绘制背景矩形及蛇身食物
    api_boxfilwin(win, 0, TITLEBAR_HEIGHT, 
                  WIN_WIDTH - 1, WIN_HEIGHT - 1, COLOR_BG);
    
    // 绘制蛇
    for (int i = 0; i < snake.length; i++) {
        draw_cell(win, snake.x[i], snake.y[i], COLOR_SNAKE);
    }
	
	draw_cell(win, food_x, food_y, COLOR_FOOD);	
	
}

// 生成食物
void generate_food() {
    int valid;
    do {
        valid = 1;
        food_x = rand() % WIDTH;
        food_y = rand() % HEIGHT;
        
        // 检查食物是否在蛇身上
        for (int i = 0; i < snake.length; i++) {
            if (snake.x[i] == food_x && snake.y[i] == food_y) {
                valid = 0;
                break;
            }
        }
    } while (!valid);
}

// 移动蛇
void move_snake() {
    if (game_over) return;
    
    // 保存旧头部位置
    int head_x = snake.x[0];
    int head_y = snake.y[0];
    
    // 根据方向移动头部
    switch(snake.dir) {
        case DIR_RIGHT: head_x++; break;
        case DIR_DOWN: head_y++; break;
        case DIR_LEFT: head_x--; break;
        case DIR_UP: head_y--; break;
    }
    
    // 检查是否撞墙
    if (head_x < 0 || head_x >= WIDTH || head_y < 0 || head_y >= HEIGHT) {
        game_over = 1;
        return;
    }
    
    // 检查是否撞到自己
    for (int i = 0; i < snake.length; i++) {
        if (snake.x[i] == head_x && snake.y[i] == head_y) {
            game_over = 1;
            return;
        }
    }
	
	
    
    // 移动蛇身（从尾部向前移动）
    for (int i = snake.length - 1; i > 0; i--) {
        snake.x[i] = snake.x[i - 1];
        snake.y[i] = snake.y[i - 1];
    }
    
    // 设置新的头部位置
    snake.x[0] = head_x;
    snake.y[0] = head_y;
    
    // 检查是否吃到食物
    if (head_x == food_x && head_y == food_y) {
        // 增加长度
        snake.length++;
        snake.x[snake.length - 1] = snake.x[snake.length - 2];
        snake.y[snake.length - 1] = snake.y[snake.length - 2];
        
        // 生成新食物
        generate_food();
        
        // 增加分数
        score += 10;
        
        // 增加速度（调整移动间隔）
        if (move_interval > 1) {
            move_interval--;
			speed = 200 * 20 / move_interval;
        }
		
		
		api_boxfilwin(win, 0, 25, 
                  299, 50, 13);
				  
	char score_str[20];
	sprintf(score_str, "Score: %05d", score);
	api_putstrwin(win, 5, TITLEBAR_HEIGHT1 + 5, COLOR_TEXT, 12, score_str);
	
	// 绘制速度信息
	char speed_str[30];
	sprintf(speed_str, "Speed: %06d", speed);
	api_putstrwin(win, WIN_WIDTH - 120, TITLEBAR_HEIGHT1 + 5, COLOR_TEXT, 13, speed_str);
		
		
	
    }
	
}

// 绘制游戏界面
void draw_game() {
    // 绘制游戏区域背景（标题栏以下部分）
	
    //api_boxfilwin(win, 0, TITLEBAR_HEIGHT, 
    //              WIN_WIDTH - 1, WIN_HEIGHT - 1, COLOR_BG);
    
    // 绘制蛇
    draw_cell(win, old_x, old_y, COLOR_BG);
    draw_cell(win, snake.x[0], snake.y[0], COLOR_SNAKE);
	draw_cell(win, snake.x[snake.length-1], snake.y[snake.length-1], COLOR_SNAKE);
    
	
	old_x = snake.x[snake.length-1];
	old_y = snake.y[snake.length-1];
	
	draw_cell(win, food_x, food_y, COLOR_FOOD);
	

    
    
    // 绘制游戏状态
    if (game_over) {
        api_putstrwin(win, WIN_WIDTH/2 - 40, TITLEBAR_HEIGHT + WIN_HEIGHT/2 - 30, 
                     COLOR_TEXT, 18, "Game Over!");
        api_putstrwin(win, WIN_WIDTH/2 - 40, TITLEBAR_HEIGHT + WIN_HEIGHT/2 - 15, 
                     COLOR_TEXT, 20, "Press R to restart");
    }
    
    // 刷新整个窗口区域
    
}

// 处理输入
void handle_input(int key) {
    // 处理方向键
    int new_dir = snake.dir;
    
    switch(key) {
        case '8':  // 上
            if (snake.dir != DIR_DOWN) {new_dir = DIR_UP; key_change_snake=1;}
            break;
        case '2':  // 下
            if (snake.dir != DIR_UP) {new_dir = DIR_DOWN;key_change_snake=1;}
            break;
        case '4':  // 左
            if (snake.dir != DIR_RIGHT) {new_dir = DIR_LEFT;key_change_snake=1;}
            break;
        case '6':  // 右
            if (snake.dir != DIR_LEFT) {new_dir = DIR_RIGHT;key_change_snake=1;}
            break;
        case 'r':
        case 'R':
            if (game_over) {
                init_game();
                move_interval = MOVE_INTERVAL;
                speed = 200;
				return;
            }
            break;
    }
    snake.dir = new_dir;
}

// 主函数
int main() {
    // 创建窗口缓冲区（包括标题栏区域）
    char buf[WIN_WIDTH * WIN_HEIGHT];
    
    // 创建窗口
    win = api_openwin(buf, WIN_WIDTH, WIN_HEIGHT, -1, "Snake Game");
    
    // 初始化游戏
    init_game();
    
    // 绘制初始界面
    draw_game();
    
    // 创建计时器
    timer = api_alloctimer();
    api_inittimer(timer, 128);
    
    // 设置初始定时器为10ms
    api_settimer(timer, TIMER_TIME);
    
    // 游戏主循环
    while (1) {
        int key = api_getkey(1);
        
        if (key == 128) {  // 计时器超时（50ms）
            tick_counter++;
            
            // 每4次超时（200ms）移动一次蛇
            if (tick_counter >= move_interval || key_change_snake) {
                move_snake();
				
				
				
				if(game_over)
				{	int count=0;
					api_settimer(timer, 20);
					int key;
					while(1)
					{
						key = api_getkey(1);
						if(key==128)
						{
							if(count%2==0)
							{
								for (int i = 0; i < snake.length; i++) {
									draw_cell(win,snake.x[i], snake.y[i], COLOR_BG);
								}								
							
							}
						else
							{
								for (int i = 0; i < snake.length; i++) {
									draw_cell(win,snake.x[i], snake.y[i], COLOR_SNAKE);
								}
							}
						count++;
						if(count<6)
							api_settimer(timer, 20);
						}
						if(count==6)
							break;
					}
					
					    if (game_over) {
								api_putstrwin(win, WIN_WIDTH/2 - 40, TITLEBAR_HEIGHT + WIN_HEIGHT/2 - 30, 
											 COLOR_TEXT, 18, "Game Over!");
								api_putstrwin(win, WIN_WIDTH/2 - 40, TITLEBAR_HEIGHT + WIN_HEIGHT/2 - 15, 
											 COLOR_TEXT, 20, "Press R to restart");
										}
					
					while(1)
					{
						key = api_getkey(1);
						if(key=='R' || key== 'r')
						{
							init_game();
							move_interval = MOVE_INTERVAL;
							speed = 200;
							break;
						}
					}
					
					game_over = 0;
					
					//api_settimer(timer, TIMER_TIME);
				}
				
				
				
				if(tick_counter >= move_interval)
					tick_counter = 0;
				if(key_change_snake)
					key_change_snake=0;
            }
			       
            // 更新画面
            draw_game();
            
            // 重新设置定时器为10ms
            api_settimer(timer, TIMER_TIME);
        } 
        else if (key != 0) {  // 有按键输入
            handle_input(key);
            
            // 如果有按键，我们立即更新画面以显示新的方向（可选）
            // 如果不希望立即更新，可以注释掉下面这行
            
			//draw_game();
        }
    }
    
    return 0;
}