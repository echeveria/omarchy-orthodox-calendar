import QtQuick

// The three-bar Orthodox cross, drawn rather than typed: no icon font carries
// it, and U+2626 falls to whichever symbol font the system happens to have.
Item {
  id: root

  property real size: 16
  property color color: "white"
  readonly property real stroke: Math.max(1.4, size * 0.105)

  implicitWidth: size
  implicitHeight: size

  Rectangle {
    x: (root.width - width) / 2
    width: root.stroke
    height: root.size
    y: (root.height - height) / 2
    color: root.color
    antialiasing: true
  }

  Rectangle {
    x: (root.width - width) / 2
    y: (root.height - root.size) / 2 + root.size * 0.13
    width: root.size * 0.30
    height: root.stroke
    color: root.color
    antialiasing: true
  }

  Rectangle {
    x: (root.width - width) / 2
    y: (root.height - root.size) / 2 + root.size * 0.32
    width: root.size * 0.64
    height: root.stroke
    color: root.color
    antialiasing: true
  }

  // The footrest, higher on the viewer's left.
  Rectangle {
    x: (root.width - width) / 2
    y: (root.height - root.size) / 2 + root.size * 0.70
    width: root.size * 0.44
    height: root.stroke
    rotation: 24
    color: root.color
    antialiasing: true
  }
}
