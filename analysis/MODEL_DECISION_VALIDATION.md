# Modellentscheidung: OOF-Gegenprobe

Aufruf aus dem Template-Root: `Rscript analysis/validate_model_decision_projects.R`.
Die Auswertung liest lokale Projektartefakte und setzt deren vorhandene
Zeilenreihenfolge voraus. Sie trainiert keine Modelle und aendert keine DB.

| Projekt | Metrik | Basis | Log | Blend | Log-Gewicht |
|---|---|---:|---:|---:|---:|
| Diamonds | RMSE | 554.71 | 546.70 | 544.84 | 0.69 |
| House Prices | RMSE | 33516.54 | 34869.34 | 33584.89 | 0.075 |
| Allstate | MAE | 1214.97 | 1176.05 | 1171.65 | 0.76 |

Die Metriken folgen den Projektzielen in den jeweiligen `000_config.R`:
Diamonds und House Prices verwenden RMSE fuer Preisprognosen, wodurch grosse
absolute Fehler staerker gewichtet werden. Allstate verwendet MAE fuer
Schadenhoehen, um typische absolute Abweichungen trotz extremer Schaeden
abzubilden. Das ist keine universelle Empfehlung: Bei anderer fachlicher
Kostenfunktion muss die Metrik vor der Auswahl neu festgelegt werden.
RMSE ist bei Allstate nur eine Zusatzdiagnose. Das Skript nutzt aus dem
Template ausschliesslich `modules/model_decision.R`; Projektartefakte und
`data.table` bleiben externe Voraussetzungen.

Gewichte und ggf. Smearing werden fuer jeden Meta-Fold nur auf den anderen
OOF-Zeilen geschaetzt. Die Basismodelle werden nicht neu trainiert: deren
Trainingsdaten koennen die Meta-Validierungszeilen enthalten. Dies ist daher
keine vollstaendig verschachtelte CV und bleibt explorativ. Fuer eine
unabhaengige Bewertung sind aeussere Splits mit erneutem Basistraining und
innerer Kalibrierung/Selektion oder ein unangetasteter Holdout erforderlich.
Die Gewichte in der Tabelle sind Mittelwerte der Meta-Folds.
row_id wird als eindeutiger, gueltiger Positionsindex geprueft. Bei Diamonds
wird die mitgespeicherte Wahrheit abgeglichen; House und Allstate enthalten
keine Wahrheit im OOF-Artefakt, daher bleibt deren Zeilenidentitaet eine
Annahme des erzeugenden Skripts.
Vor einer Bestaetigung muessen die erzeugenden Projekte stabile IDs und
Wahrheiten gemeinsam mit den Prognosen speichern und beim Join pruefen.
Das Gate verlangt bei Holdout-Verwendung disjunkte Entwicklungs- und
Holdout-IDs sowie positiven gepoolten OOF-, Fold- und Holdout-Gewinn.
Kein passender neuer Holdout wird an das Gate uebergeben: Status jeweils
`needs_holdout`. Der bestehende Workflow bleibt aktiv.

Top-1%-SSE-Anteile des OOF-Kandidaten: Diamonds 36.7%, House 58.8%,
Allstate 40.7%. Bei MAE ist SSE nur eine Zusatzdiagnose. Segment- und
Zielbandberichte koennen ueber `residual_diagnostics()` erzeugt werden.

Das Budget-Gate ist ein optionaler Entscheidungshilfe-Aufruf, kein
automatischer Trainer. Es entscheidet nur ueber weitere Versuche und ersetzt
keine modell- oder datenspezifische Kosten-Nutzen-Pruefung. Der Aufrufer muss
OOF-Identitaet, getrennte Kalibrierung und einen unberuehrten Holdout sichern.
