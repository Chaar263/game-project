extends Area2D
# 尖刺：碰到玩家就把他送回出生点

func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node) -> void:
	if body.is_in_group("player") and body.has_method("respawn"):
		body.respawn()
