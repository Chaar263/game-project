extends Area2D
## 宝石：碰到玩家即收集
## 关卡（level.gd）在开局时连接 collected 信号，用来计数并判断通关

signal collected

func _ready() -> void:
	add_to_group("gem")
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node) -> void:
	if body.is_in_group("player"):
		collected.emit()
		queue_free()
