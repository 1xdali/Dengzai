import SwiftUI

/// Third-party notices shown in 设置 → 感谢开源; the copyright lines and license texts must ship with every build.
struct OpenSourceCredit:Identifiable {
    let id:String
    let name:String
    let author:String
    let license:String
    let usage:String
    let url:String
    let notice:String
}
enum OpenSourceCredits {
    static let all:[OpenSourceCredit]=[
        .init(id:"glint",name:"Glint",author:"salahu01",license:"MIT",usage:"桌面时钟的时间模型、提示音与运行状态检测",url:"https://github.com/salahu01/glint-app",notice:mit("Copyright (c) 2026 salahu01")),
        .init(id:"bloub",name:"Bloub",author:"Jérémy Perret",license:"MIT",usage:"创作伙伴的头像轮廓与眼睛",url:"https://github.com/jeremy-prt/bloub",notice:mit("Copyright (c) 2026 Jérémy Perret")),
        .init(id:"phosphor",name:"Phosphor Icons",author:"Phosphor Icons",license:"MIT",usage:"界面图标",url:"https://phosphoricons.com",notice:mit("Copyright (c) 2023 Phosphor Icons")),
        .init(id:"ark-pixel",name:"Ark Pixel Font 方舟像素字体",author:"TakWolf",license:"SIL OFL 1.1",usage:"顶部栏、时钟终端主题与提醒的中文像素字",url:"https://github.com/TakWolf/ark-pixel-font",notice:(try? String(contentsOf:Bundle.main.url(forResource:"ArkPixel-OFL",withExtension:"txt",subdirectory:"Fonts") ?? URL(fileURLWithPath:"Resources/Fonts/ArkPixel-OFL.txt"),encoding:.utf8)) ?? ("Copyright (c) 2021, TakWolf (https://takwolf.com).\n\nThis Font Software is licensed under the SIL Open Font License, Version 1.1.\n\n"+oflBody)),
        .init(id:"zcool-kuaile",name:"ZCOOL KuaiLe 站酷快乐体",author:"ZCOOL KuaiLe Project Authors",license:"SIL OFL 1.1",usage:"时钟灯仔主题的数字与中文",url:"https://github.com/googlefonts/zcool-kuaile",notice:(try? String(contentsOf:Bundle.main.url(forResource:"ZCOOL-OFL",withExtension:"txt",subdirectory:"Fonts") ?? URL(fileURLWithPath:"Resources/Fonts/ZCOOL-OFL.txt"),encoding:.utf8)) ?? ("Copyright 2018 The ZCOOL KuaiLe Project Authors (https://github.com/googlefonts/zcool-kuaile)\n\nThis Font Software is licensed under the SIL Open Font License, Version 1.1.\n\n"+oflBody)),
        .init(id:"natural-earth",name:"Natural Earth",author:"Natural Earth",license:"公有领域",usage:"登机牌背景的点阵世界地图",url:"https://www.naturalearthdata.com",notice:"Made with Natural Earth. Free vector and raster map data @ naturalearthdata.com. Public domain."),
        .init(id:"hyperliquid",name:"Hyperliquid 币种标识",author:"Hyperliquid",license:"商标归属各自所有者",usage:"设置中行情交易对的 BTC、ETH、HYPE 标识",url:"https://app.hyperliquid.xyz",notice:"BTC, ETH and HYPE identity marks were retrieved from Hyperliquid's public coin-icon assets and are bundled locally. The marks identify the corresponding assets and remain the property of their owners."),
    ]
    private static func mit(_ copyright:String)->String { "MIT License\n\n"+copyright+"\n\n"+mitBody }
    private static let oflBody="-----------------------------------------------------------\nSIL OPEN FONT LICENSE Version 1.1 - 26 February 2007\n-----------------------------------------------------------\n\nPREAMBLE\nThe goals of the Open Font License (OFL) are to stimulate worldwide\ndevelopment of collaborative font projects, to support the font creation\nefforts of academic and linguistic communities, and to provide a free and\nopen framework in which fonts may be shared and improved in partnership\nwith others.\n\nThe OFL allows the licensed fonts to be used, studied, modified and\nredistributed freely as long as they are not sold by themselves. The\nfonts, including any derivative works, can be bundled, embedded,\nredistributed and/or sold with any software provided that any reserved\nnames are not used by derivative works. The fonts and derivatives,\nhowever, cannot be released under any other type of license. The\nrequirement for fonts to remain under this license does not apply\nto any document created using the fonts or their derivatives.\n\nDEFINITIONS\n\"Font Software\" refers to the set of files released by the Copyright\nHolder(s) under this license and clearly marked as such. This may\ninclude source files, build scripts and documentation.\n\n\"Reserved Font Name\" refers to any names specified as such after the\ncopyright statement(s).\n\n\"Original Version\" refers to the collection of Font Software components as\ndistributed by the Copyright Holder(s).\n\n\"Modified Version\" refers to any derivative made by adding to, deleting,\nor substituting -- in part or in whole -- any of the components of the\nOriginal Version, by changing formats or by porting the Font Software to a\nnew environment.\n\n\"Author\" refers to any designer, engineer, programmer, technical\nwriter or other person who contributed to the Font Software.\n\nPERMISSION & CONDITIONS\nPermission is hereby granted, free of charge, to any person obtaining\na copy of the Font Software, to use, study, copy, merge, embed, modify,\nredistribute, and sell modified and unmodified copies of the Font\nSoftware, subject to the following conditions:\n\n1) Neither the Font Software nor any of its individual components,\nin Original or Modified Versions, may be sold by itself.\n\n2) Original or Modified Versions of the Font Software may be bundled,\nredistributed and/or sold with any software, provided that each copy\ncontains the above copyright notice and this license. These can be\nincluded either as stand-alone text files, human-readable headers or\nin the appropriate machine-readable metadata fields within text or\nbinary files as long as those fields can be easily viewed by the user.\n\n3) No Modified Version of the Font Software may use the Reserved Font\nName(s) unless explicit written permission is granted by the corresponding\nCopyright Holder. This restriction only applies to the primary font name as\npresented to the users.\n\n4) The name(s) of the Copyright Holder(s) or the Author(s) of the Font\nSoftware shall not be used to promote, endorse or advertise any\nModified Version, except to acknowledge the contribution(s) of the\nCopyright Holder(s) and the Author(s) or with their explicit written\npermission.\n\n5) The Font Software, modified or unmodified, in part or in whole,\nmust be distributed entirely under this license, and must not be\ndistributed under any other license. The requirement for fonts to\nremain under this license does not apply to any document created\nusing the Font Software.\n\nTERMINATION\nThis license becomes null and void if any of the above conditions are\nnot met.\n\nDISCLAIMER\nTHE FONT SOFTWARE IS PROVIDED \"AS IS\", WITHOUT WARRANTY OF ANY KIND,\nEXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO ANY WARRANTIES OF\nMERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT\nOF COPYRIGHT, PATENT, TRADEMARK, OR OTHER RIGHT. IN NO EVENT SHALL THE\nCOPYRIGHT HOLDER BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY,\nINCLUDING ANY GENERAL, SPECIAL, INDIRECT, INCIDENTAL, OR CONSEQUENTIAL\nDAMAGES, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING\nFROM, OUT OF THE USE OR INABILITY TO USE THE FONT SOFTWARE OR FROM\nOTHER DEALINGS IN THE FONT SOFTWARE."
    private static let mitBody="Permission is hereby granted, free of charge, to any person obtaining a copy\nof this software and associated documentation files (the \"Software\"), to deal\nin the Software without restriction, including without limitation the rights\nto use, copy, modify, merge, publish, distribute, sublicense, and/or sell\ncopies of the Software, and to permit persons to whom the Software is\nfurnished to do so, subject to the following conditions:\n\nThe above copyright notice and this permission notice shall be included in all\ncopies or substantial portions of the Software.\n\nTHE SOFTWARE IS PROVIDED \"AS IS\", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR\nIMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,\nFITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE\nAUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER\nLIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,\nOUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE\nSOFTWARE."
}

struct OpenSourceCreditsView:View {
    @State private var expanded:String?
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:SettingsMetrics.sectionGap) {
                Text("灯仔站在这些开源项目和公开资料的肩膀上。感谢每一位作者。").font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted).padding(.horizontal,SettingsMetrics.cardInset)
                SettingsCard {
                    SettingsDividedStack {
                        ForEach(OpenSourceCredits.all) { credit in row(credit) }
                    }
                }
            }.padding(.horizontal,SettingsMetrics.pageInset).padding(.top,8).padding(.bottom,SettingsMetrics.pageInset)
                .frame(maxWidth:.infinity,alignment:.leading)
        }
    }
    private func row(_ credit:OpenSourceCredit)->some View {
        VStack(alignment:.leading,spacing:8) {
            HStack(alignment:.center,spacing:12) {
                VStack(alignment:.leading,spacing:3) {
                    HStack(spacing:6) {
                        Text(credit.name).font(SettingsMetrics.body.weight(.medium)).foregroundStyle(SettingsMetrics.ink)
                        Text(credit.license).font(.system(size:11,weight:.medium)).foregroundStyle(SettingsMetrics.muted).padding(.horizontal,6).padding(.vertical,1.5).background(Color.black.opacity(0.05),in:Capsule())
                    }
                    Text(credit.author+" · "+credit.usage).font(SettingsMetrics.caption).foregroundStyle(SettingsMetrics.muted)
                }
                Spacer(minLength:12)
                if let url=URL(string:credit.url) { Button("主页") { NSWorkspace.shared.open(url) }.buttonStyle(SettingsActionStyle()) }
                Button(expanded == credit.id ? "收起" : "许可") { withAnimation(.easeOut(duration:0.15)) { expanded = expanded == credit.id ? nil : credit.id } }.buttonStyle(SettingsActionStyle())
            }
            if expanded == credit.id {
                ScrollView { Text(credit.notice).font(.system(size:11,design:.monospaced)).foregroundStyle(SettingsMetrics.muted).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading).padding(10) }
                    .frame(maxHeight:220).background(Color.black.opacity(0.035),in:RoundedRectangle(cornerRadius:8,style:.continuous))
            }
        }.padding(.vertical,4)
    }
}
