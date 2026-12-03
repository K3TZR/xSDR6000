//
//  PreferencesView.swift
//  xSDR6000
//
//  Created by Douglas Adams on 3/28/21.
//  Copyright © 2021 Douglas Adams. All rights reserved.
//

import SwiftUI
import xLib6000

struct PreferencesView: View {

    @StateObject var api = Api.sharedInstance

    var body: some View {
        TabView {
            RadioView(api: api)
                .tabItem {
                    Text("Radio")
                }.padding(.horizontal, 10)

            NetworkView()
                .tabItem {
                    Text("Network")
                }
            GpsView()
                .tabItem {
                    Text("Gps")
                }
            TxView()
                .tabItem {
                    Text("Tx")
                }
            PhoneCwView()
                .tabItem {
                    Text("Phone/Cw")
                }
            RxView()
                .tabItem {
                    Text("Rx")
                }
            FiltersView()
                .tabItem {
                    Text("Filters")
                }
            XvtrView()
                .tabItem {
                    Text("Xvtr")
                }
            ColorsView()
                .tabItem {
                    Text("Colors")
                }
            InfoView()
                .tabItem {
                    Text("Info")
                }
        }
        .frame(minWidth: 600, minHeight: 400)
    }
}

struct PreferencesView_Previews: PreviewProvider {
    static var previews: some View {
        PreferencesView()
    }
}

struct RadioView: View {
    @ObservedObject var api: Api

    @State var selected: Int = 2

    var body: some View {

        VStack {
            Spacer()
            HStack(spacing: 40) {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Serial Number")
                    Text("Version")
                    Text("Options")
                }
                VStack(alignment: .leading, spacing: 20) {
                    Text(api.radio?.packet.serialNumber ?? "")
                        .foregroundColor(.secondary)
                    Text(api.radio?.packet.firmwareVersion ?? "")
                        .foregroundColor(.secondary)
                    Text(api.radio?.radioOptions ?? "none")
                        .foregroundColor(.secondary)
                }
                VStack(alignment: .leading, spacing: 20) {
                    Text("Region")
                    Toggle("Remote On", isOn: $api.radio?.remoteOnEnabled ?? false)
                    Toggle("FlexControl", isOn: $api.radio?.flexControlEnabled ?? false)
                }
                VStack(alignment: .leading) {
                    Text(api.radio?.region ?? "")
                        .foregroundColor(.secondary)
                        .padding(.bottom, 70)
                }
                VStack(alignment: .leading) {
                    Button("Change") { }
                        .padding(.bottom, 70)
                }
            }
            Spacer()
            Divider()
            Spacer()
            HStack {
                Picker(selection: $selected, label: Text("")) {
                    Text("Model")
                        .tag(1)
                        .padding(.top, 4)
                        .padding(.bottom, 8)
                    Text("Callsign")
                        .tag(2)
                        .padding(.bottom, 8)
                    Text("Nickname")
                        .tag(3)
                        .padding(.bottom, 8)
                }
                .pickerStyle(RadioGroupPickerStyle())
                VStack(alignment: .leading, spacing: 12) {
                    Text(api.radio?.radioModel ?? "")
                        .foregroundColor(.secondary)
                    TextField("", text: $api.radio?.callsign ?? "")
                    TextField("", text: $api.radio?.nickname ?? "")
                }
            }
            Spacer()
        }
    }
}

struct NetworkView: View {
    var body: some View {
        Text("Network View")
    }
}

struct GpsView: View {
    var body: some View {
        Text("GPS View")
    }
}

struct TxView: View {
    var body: some View {
        Text("TX View")
    }
}

struct PhoneCwView: View {
    var body: some View {
        Text("Phone/CW View")
    }
}

struct RxView: View {
    var body: some View {
        Text("Rx View")
    }
}

struct FiltersView: View {
    var body: some View {
        Text("Filters View")
    }
}
struct XvtrView: View {
    var body: some View {
        Text("Xvtr View")
    }
}

struct ColorsView: View {
    var body: some View {
        Text("Colors View")
    }
}

struct InfoView: View {
    var body: some View {
        Text("Info View")
    }
}
