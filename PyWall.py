import random
import os
import ctypes

path = 'D:\Aravindh\Wallpapers'
wall_list = os.listdir(path)
n = random.randint(0,len(wall_list))
print(path+wall_list[n])
ctypes.windll.user32.SystemParametersInfoW(20, 0, path+"/"+wall_list[n] , 0)