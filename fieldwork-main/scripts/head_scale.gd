extends SkeletonModifier3D
# Shrinks the oversized cartoon head. Runs after the animation each frame.

func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton:
		var head := skeleton.find_bone("Head")
		skeleton.set_bone_pose_scale(head, Vector3.ONE * 0.72)
