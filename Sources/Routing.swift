import AppKit

extension Surface {
    // A name drag owns only the route. The written steps and the incoming
    // rule on every other voice survive both a connection and a disconnection.
    func setSource(_ source: Int?, for row: Int) {
        m.edit(row) { lane in
            guard let source else { lane.voice.rule = 0; return }
            if lane.voice.rule == 0 {
                lane.voice.rule = 1
                lane.voice.delay = 1
            }
            lane.voice.source = source
        }
    }

    func dropRow(at point: CGPoint, from source: Int) -> Int? {
        guard rows.indices.contains(source), let row=rows.firstIndex(where: { $0.contains(point) }),
              row != source else { return nil }
        return row
    }

    func isLinked(_ source: Int, _ row: Int) -> Bool {
        let v=m.lanes[row].voice
        return v.rule != 0 && v.source == source
    }

    func finishRoute(from source: Int, at point: CGPoint) {
        guard let row=dropRow(at:point,from:source) else { return }
        checkpoint()
        setSource(isLinked(source,row) ? nil:source,for:row)
        selected=row; inspectorTab=1
    }

    var routing: Int? {
        guard moved, case .select(let i)=pressed?.action else { return nil }
        return i
    }

    func drawRoute() {
        guard let source=routing, let p=feel.pointer else { return }
        let row=dropRow(at:p,from:source)
        let disconnect=row.map { isLinked(source,$0) } ?? false
        let color = disconnect ? hot:accent
        let start = CGPoint(x:rows[source].minX+81,y:rows[source].midY)
        var end=p
        if let row {
            let destination=rows[row]
            end=CGPoint(x:destination.minX+81,y:destination.midY)
            let border=NSBezierPath(roundedRect:destination.insetBy(dx:-5,dy:1),xRadius:5,yRadius:5)
            color.setStroke()
            border.lineWidth=1.5
            border.stroke()
        }
        let line=NSBezierPath()
        line.move(to:start)
        let curve = row == nil ? 0.0:22.0
        line.curve(to:end,controlPoint1:CGPoint(x:start.x+curve,y:start.y),
                   controlPoint2:CGPoint(x:end.x+curve,y:end.y))
        white.setStroke(); line.lineWidth=4; line.stroke()
        color.setStroke(); line.lineWidth=2; line.stroke()
        dot(start,3,color)
        dot(end,5,color)
        dot(end,2,white)
    }

    func routeHint(_ source: Int) -> String {
        guard let point=feel.pointer, let row=dropRow(at:point,from:source) else {
            return "Drop on another row to connect it. Esc cancels."
        }
        let action = isLinked(source,row) ? "Disconnect":"Connect"
        return action+"   "+m.name(source)+" → "+m.name(row)+"     ·     Release to apply"
    }
}
