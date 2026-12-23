using System;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;

namespace CoopLauncher
{
    // A border with cut corners, the shape of the game's panels and buttons.
    public sealed class Chamfer : Border
    {
        public static readonly DependencyProperty CutProperty = DependencyProperty.Register("Cut", typeof(double),
            typeof(Chamfer), new FrameworkPropertyMetadata(8.0, FrameworkPropertyMetadataOptions.AffectsRender));

        public double Cut
        {
            get { return (double)GetValue(CutProperty); }
            set { SetValue(CutProperty, value); }
        }

        protected override void OnRender(DrawingContext context)
        {
            double line = BorderThickness.Left, inset = line / 2, cut = Cut;
            double right = ActualWidth - inset, bottom = ActualHeight - inset;
            if (right <= 2 * cut || bottom <= cut) return;
            var shape = new StreamGeometry();
            using (StreamGeometryContext path = shape.Open())
            {
                path.BeginFigure(new Point(inset + cut, inset), true, true);
                path.PolyLineTo(new[]
                {
                    new Point(right - cut, inset), new Point(right, inset + cut),
                    new Point(right, bottom - cut), new Point(right - cut, bottom),
                    new Point(inset + cut, bottom), new Point(inset, bottom - cut), new Point(inset, inset + cut)
                }, true, false);
            }
            shape.Freeze();
            context.DrawGeometry(Background, BorderBrush == null ? null : new Pen(BorderBrush, line), shape);
        }
    }

    // Space, an orange nebula to the right and the wire globe in it, under the game's scan lines.
    public sealed class Backdrop : FrameworkElement
    {
        protected override void OnRender(DrawingContext context)
        {
            var all = new Rect(0, 0, ActualWidth, ActualHeight);
            context.PushClip(new RectangleGeometry(all));
            context.DrawRectangle(new LinearGradientBrush(Color.FromRgb(5, 12, 24), Color.FromRgb(12, 22, 38), 0), null, all);

            var random = new Random(3300);
            for (int i = 0; i < 150; i++)
            {
                double size = random.NextDouble() < 0.1 ? 1.1 : 0.6;
                var star = new SolidColorBrush(Color.FromArgb((byte)random.Next(60, 200), 200, 225, 255));
                context.DrawEllipse(star, null, new Point(random.NextDouble() * all.Width, random.NextDouble() * all.Height), size, size);
            }

            Glow(context, all, 0.98, 0.62, 0.58, 0.95, Color.FromArgb(235, 214, 84, 14));
            Glow(context, all, 1.02, 0.80, 0.36, 0.62, Color.FromArgb(200, 255, 178, 46));
            Glow(context, all, 0.80, 0.10, 0.30, 0.42, Color.FromArgb(90, 176, 44, 20));

            Globe(context, new Point(all.Width * 0.86, all.Height * 0.60), all.Height * 0.40);

            var scan = new SolidColorBrush(Color.FromArgb(38, 0, 0, 0));
            for (double y = 0; y < all.Height; y += 3) context.DrawRectangle(scan, null, new Rect(0, y, all.Width, 1));
            context.Pop();
        }

        private static void Glow(DrawingContext context, Rect all, double x, double y, double radiusX, double radiusY, Color color)
        {
            var brush = new RadialGradientBrush();
            brush.GradientStops.Add(new GradientStop(color, 0));
            brush.GradientStops.Add(new GradientStop(Color.FromArgb((byte)(color.A * 0.45), color.R, color.G, color.B), 0.45));
            brush.GradientStops.Add(new GradientStop(Color.FromArgb(0, color.R, color.G, color.B), 1));
            context.DrawEllipse(brush, null, new Point(all.Width * x, all.Height * y), all.Width * radiusX, all.Height * radiusY);
        }

        private static void Globe(DrawingContext context, Point center, double radius)
        {
            context.DrawEllipse(new SolidColorBrush(Color.FromArgb(70, 8, 10, 20)), null, center, radius, radius);
            var front = new Pen(new SolidColorBrush(Color.FromArgb(170, 255, 214, 130)), 1);
            var back = new Pen(new SolidColorBrush(Color.FromArgb(45, 255, 214, 130)), 1);
            for (int degrees = 0; degrees < 180; degrees += 15)
                Ring(context, center, radius, front, back, degrees, true);
            for (int degrees = -75; degrees <= 75; degrees += 15)
                Ring(context, center, radius, front, back, degrees, false);
            context.DrawEllipse(null, new Pen(new SolidColorBrush(Color.FromArgb(220, 255, 226, 160)), 1.4), center, radius, radius);
        }

        // One meridian or parallel of a sphere turned to the viewer and leaning.
        private static void Ring(DrawingContext context, Point center, double radius, Pen front, Pen back, double degrees, bool meridian)
        {
            double fixedAngle = degrees * Math.PI / 180, tilt = 0.42, lean = -0.38;
            Point last = new Point();
            for (int step = 0; step <= 72; step++)
            {
                double a = step * Math.PI / 36;
                double latitude = meridian ? a : fixedAngle, longitude = meridian ? fixedAngle : a;
                double x = Math.Cos(latitude) * Math.Cos(longitude), y = Math.Sin(latitude), z = Math.Cos(latitude) * Math.Sin(longitude);
                double y2 = y * Math.Cos(tilt) - z * Math.Sin(tilt), z2 = y * Math.Sin(tilt) + z * Math.Cos(tilt);
                var point = new Point(center.X + radius * (x * Math.Cos(lean) - y2 * Math.Sin(lean)),
                    center.Y - radius * (x * Math.Sin(lean) + y2 * Math.Cos(lean)));
                if (step > 0) context.DrawLine(z2 >= 0 ? front : back, last, point);
                last = point;
            }
        }
    }
}
