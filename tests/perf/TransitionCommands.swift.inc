// SPDX-License-Identifier: GPL-2.0-or-later
                // Inserted only into the bounded, foreground Debug harness.
                if ["frames", "schedule", "drain", "direct", "spacing", "calibrate"].contains(op) {
                    guard self.active, UIApplication.shared.applicationState == .active else { return }
                    var data = Data(("OK " + op + "\n").utf8)
                    do {
                        if op == "calibrate" {
                            for _ in 0..<24 {
                                let before = DispatchTime.now().uptimeNanoseconds
                                let sample = try await self.runtimeShell("read u rest < /proc/uptime; echo \"$u\"", limit: .seconds(2))
                                let after = DispatchTime.now().uptimeNanoseconds
                                guard self.runActive, self.runMark == mark, self.active,
                                      !self.androidIsGoingDown, sample.exitCode == 0,
                                      let uptime = Double(sample.text.trimmingCharacters(in: .whitespacesAndNewlines))
                                else { return }
                                data.append(Data("\(before) \(uptime) \(after)\n".utf8))
                            }
                        } else if op == "drain" {
                            let events = NSMutableData()
                            NotificationCenter.default.post(name: Notification.Name("HostTransitionCapture"), object: events)
                            data.append((events as Data).base64EncodedData())
                        } else {
                            let policy = op == "direct" || op == "spacing"
                            let name = policy ? "HostTransitionDuration" : "HostTransitionCapture"
                            NotificationCenter.default.post(name: Notification.Name(name), object: op)
                        }
                        try data.write(to: response, options: .atomic)
                    } catch { return }
                    continue
                }
