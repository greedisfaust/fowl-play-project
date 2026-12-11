## An editor-authored tutorial objective. Text and order live in the lesson scenes.
## TutorialController observes gameplay; this node never changes game state.
class_name TutorialLesson
extends Node

enum Goal {
	READ,
	LOOK,
	MOVE,
	SPRINT,
	JUMP,
	FOCUS,
	GRAB,
	DROP,
	THROW,
	JAB,
	CHARGE,
	PARRY,
	CASINO,
	WAGER,
}

@export var lesson_id: StringName = &""
@export var title: String = ""
@export_multiline var instruction: String = ""
@export_multiline var tip: String = ""
@export var goal: Goal = Goal.READ
@export_range(0.01, 100.0, 0.01) var target_amount: float = 1.0
@export var completion_text: String = "Done!"
