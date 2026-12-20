package org.playtable.input;

import android.graphics.PointF;
import android.util.SparseArray;
import android.view.MotionEvent;
import org.godotengine.godot.GodotActivity;

/** Preserva o ponto de soltura de gestos rápidos com dedo ou mouse. */
public abstract class PointerActivity extends GodotActivity {
    private final SparseArray<PointF> positions = new SparseArray<>();

    @Override
    public boolean dispatchTouchEvent(MotionEvent event) {
        int action = event.getActionMasked();
        int index = event.getActionIndex();
        if (action == MotionEvent.ACTION_DOWN || action == MotionEvent.ACTION_CANCEL) {
            positions.clear();
        }
        if (action == MotionEvent.ACTION_DOWN || action == MotionEvent.ACTION_POINTER_DOWN) {
            int tool = event.getToolType(index);
            if (tool == MotionEvent.TOOL_TYPE_FINGER || tool == MotionEvent.TOOL_TYPE_MOUSE) {
                positions.put(event.getPointerId(index), new PointF(event.getX(index), event.getY(index)));
            }
        } else if (action == MotionEvent.ACTION_MOVE) {
            for (int i = 0; i < event.getPointerCount(); ++i) {
                PointF p = positions.get(event.getPointerId(i));
                if (p != null) p.set(event.getX(i), event.getY(i));
            }
        } else if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_POINTER_UP) {
            int id = event.getPointerId(index);
            PointF last = positions.get(id);
            positions.remove(id);
            if (last != null && (event.getFlags() & MotionEvent.FLAG_CANCELED) == 0
                    && !last.equals(event.getX(index), event.getY(index))) {
                // A Godot encerra o toque no último MOVE recebido. O próprio UP
                // já contém o ponto final. Entregue-o sem esperar outro quadro.
                MotionEvent move = MotionEvent.obtainNoHistory(event);
                try {
                    move.setAction(MotionEvent.ACTION_MOVE);
                    super.dispatchTouchEvent(move);
                } finally {
                    move.recycle();
                }
            }
        }
        return super.dispatchTouchEvent(event);
    }
}
