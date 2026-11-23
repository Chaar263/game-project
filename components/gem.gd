extends Area2D
# 宝石：碰到玩家即收集消失（以后接分数/星尘）

func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node) -> void:
	if body.is_in_group("player"):
		queue_free()
