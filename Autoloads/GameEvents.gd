extends Node

signal portal_nearby(level_name: String)
signal portal_no_longer_nearby
signal interact
# Ideally use identifier instead of scene directly
signal portal_interacted(destination: PackedScene)

var in_transition: bool = false
