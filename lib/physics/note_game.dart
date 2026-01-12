import 'dart:async';
import 'dart:math';
import 'dart:ui';
import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/extensions.dart';
import 'package:flame_forge2d/flame_forge2d.dart';
import 'package:flutter/material.dart' as material;
import 'package:sensors_plus/sensors_plus.dart';
import '../models/note_item.dart';

class NoteGame extends Forge2DGame with TapDetector {
  final Function(NoteItem) onNoteTap; // Callback when a note is tapped
  final Function(NoteItem) onNoteDeleted; // Callback for black hole

  NoteGame({required this.onNoteTap, required this.onNoteDeleted})
      : super(gravity: Vector2(0, 10), zoom: 1.0);

  // Keep track of added bodies to facilitate "Shake to Arrange"
  List<NoteBody> noteBodies = [];
  bool isGravityOn = true;
  StreamSubscription? _accelSubscription;

  @override
  Future<void> onLoad() async {
    super.onLoad();
    // Add boundaries (walls)
    final screenSize = camera.visibleWorldRect;
    await world.add(createBoundaries(screenSize));

    // Listen to sensors for gravity
    _accelSubscription = accelerometerEventStream().listen((AccelerometerEvent event) {
      if (isGravityOn) {
        // Simple mapping: tilt phone -> gravity changes
        // -x is left, +x is right
        // +y is down (normally), -y is up
        world.gravity = Vector2(-event.x * 2, event.y * 2);
      } else {
        world.gravity = Vector2.zero();
      }
    });
  }

  @override
  void onDetach() {
    _accelSubscription?.cancel();
    super.onDetach();
  }

  void toggleGravity(bool on) {
    isGravityOn = on;
    if (!on) {
      world.gravity = Vector2.zero();
    }
  }

  void addNote(NoteItem note) {
    final body = NoteBody(note, Vector2(0, -5)); // Drop from top center
    world.add(body);
    noteBodies.add(body);
  }

  void arrangeNotes() {
    isGravityOn = false; // Turn off gravity to keep them in place
    world.gravity = Vector2.zero();
    
    double x = -8;
    double y = -15;
    for (var body in noteBodies) {
      body.body.setTransform(Vector2(x, y), 0);
      body.body.setLinearVelocity(Vector2.zero());
      body.body.setAngularVelocity(0);
      x += 11;
      if (x > 8) {
        x = -8;
        y += 7;
      }
    }
  }

  void removeNote(NoteItem note) {
     final bodyToRemove = noteBodies.firstWhere((b) => b.note.id == note.id);
     world.destroyBody(bodyToRemove.body);
     noteBodies.remove(bodyToRemove);
     remove(bodyToRemove);
  }

  @override
  void update(double dt) {
    super.update(dt);
    // Black Hole Logic: Check if any body is in the bottom right corner
    // Visible world is roughly -20 to 20 X, -30 to 30 Y depending on screen
    // Let's say Black Hole is at X > 10 and Y > 20 (Bottom Right)
    for (var body in List.of(noteBodies)) {
       final pos = body.body.position;
       if (pos.x > 10 && pos.y > 20) {
          // Sucked into black hole
          onNoteDeleted(body.note);
          removeNote(body.note);
       }
    }
  }

  @override
  void onTapDown(TapDownInfo info) {
    super.onTapDown(info);
    // Check if we tapped on any body
    // Converting screen to world is handled via info eventPosition? No, better use query.
    // Simple distance check for now as we have world coordinates of clicks via camera?
    // info.eventPosition.widget is screen.
    // info.eventPosition.game is world (if no camera zoom/move mess).
    // Let's try simple distance check
    final worldPos = screenToWorld(info.eventPosition.widget);
    
    for (var body in noteBodies) {
       final pos = body.body.position;
       // Box is 10x6
       if ((pos.x - worldPos.x).abs() < 5 && (pos.y - worldPos.y).abs() < 3) {
          onNoteTap(body.note);
          break;
       }
    }
  }
}

class NoteBody extends BodyComponent with ContactCallbacks {
  final NoteItem note;
  final Vector2 initialPosition;

  NoteBody(this.note, this.initialPosition);

  @override
  Body createBody() {
    final shape = PolygonShape();
    final width = 10.0; // World units
    final height = 6.0;
    shape.setAsBox(width / 2, height / 2, Vector2.zero(), 0);

    final fixtureDef = FixtureDef(shape)
      ..restitution = 0.6 // Bounciness
      ..density = 1.0
      ..friction = 0.3;

    final bodyDef = BodyDef()
      ..position = initialPosition
      ..type = BodyType.dynamic;

    return world.createBody(bodyDef)..createFixture(fixtureDef);
  }

  @override
  void render(Canvas canvas) {
    // Draw the card
    final paint = Paint()
      ..color = note.type == NoteType.audio ? material.Colors.blueAccent : material.Colors.deepPurpleAccent
      ..style = PaintingStyle.fill;
    
    // Using rect correlated to the shape dimensions (width=10, height=6)
    // Local coordinates: center is (0,0)
    final rect = Rect.fromCenter(center: Offset.zero, width: 10, height: 6);
    // Add Neon Glow
    final glowPaint = Paint()
      ..color = note.type == NoteType.audio ? material.Colors.cyan : material.Colors.purple
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5
      ..maskFilter = const MaskFilter.blur(BlurStyle.outer, 2);

    canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(1)), paint);
    canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(1)), glowPaint);

    // Draw Text Text
    final textSpan = TextSpan(
      text: note.content.length > 20 ? '${note.content.substring(0, 20)}...' : note.content,
      style: const TextStyle(color: material.Colors.white, fontSize: 1.0), // World unit font size
    );
    final textPainter = TextPainter(
      text: textSpan,
      textDirection: TextDirection.ltr,
    );
    textPainter.layout(maxWidth: 9);
    textPainter.paint(canvas, Offset(-4.5, -2));

    if (note.type == NoteType.audio) {
      // Draw Play Icon
      final iconPainter = TextPainter(
        text: const TextSpan(
          text: '▶',
          style: TextStyle(color: material.Colors.white, fontSize: 2.0),
        ),
        textDirection: TextDirection.ltr,
      );
      iconPainter.layout();
      iconPainter.paint(canvas, Offset(-1, 0));
    }
  }
}

// Helper for walls
List<BodyComponent> createBoundaries(Rect worldRect) {
  // Creating simple static bodies for screen edges
  // For simplicity, we just create a "floor" and maybe walls
  // Note: onLoad worldRect might not be fully ready in some versions, but let's try assuming standard viewport
  // Actually, let's create a box around the visible area
  final topLeft = Vector2(-20, -30);
  final bottomRight = Vector2(20, 30);
  
  final shape = ChainShape();
  shape.createLoop([
    Vector2(topLeft.x, topLeft.y),
    Vector2(bottomRight.x, topLeft.y),
    Vector2(bottomRight.x, bottomRight.y),
    Vector2(topLeft.x, bottomRight.y),
  ]);

  final bodyDef = BodyDef()
    ..position = Vector2.zero()
    ..type = BodyType.static;
  
  return [
    WallBody(shape, bodyDef),
  ];
}

class WallBody extends BodyComponent {
  final ChainShape shape;
  final BodyDef bodyDef;

  WallBody(this.shape, this.bodyDef);

  @override
  Body createBody() {
    final fixtureDef = FixtureDef(shape)..friction = 0.5;
    return world.createBody(bodyDef)..createFixture(fixtureDef);
  }
}
