class_name EnginePart
extends PlaceablePart

## Full-throttle force along the part's local forward axis (-Z).
@export_range(0.0, 500.0, 1.0, "or_greater", "suffix:N") var engine_power := 100.0
