@tool
class_name NoiseLayer
extends Resource

@export var frequency: float = 0.05          # 频率
@export var amplitude: float = 5.0           # 振幅
@export var fractal_octaves: int = 3         # 分形细节度 (octaves)
@export var fractal_lacunarity: float = 2.0  # 频率倍增,值偏大，细节会非常细碎
@export var fractal_gain: float = 0.5        # 振幅衰减,值越小，地形更“平滑”
@export var ridged: bool = false             # 脊状分形：做出山脊/岩壁，而不是圆滚滚的丘陵
@export var only_on_surface: bool = false    # 是否只在现有地表添加
@export var is_cave : bool = false
@export var max_lod: int = 99                # 该层只在 lod <= max_lod 时采样（细节层/洞穴可只保留近处）
@export var min_radius: float = 0.0          # 生效的最小径向距离
@export var max_radius: float = INF          # 生效的最大径向距离
