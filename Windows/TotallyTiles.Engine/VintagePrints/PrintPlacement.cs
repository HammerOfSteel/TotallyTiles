namespace TotallyTiles.Engine.VintagePrints;

public readonly record struct PrintPlacement(
    double CenterXFraction,
    double CenterYFraction,
    double WidthFraction,
    double RotationDegrees,
    bool IsFocal);
