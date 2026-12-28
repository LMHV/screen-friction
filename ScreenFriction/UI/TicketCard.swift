import SwiftUI

public struct TicketCard<TopContent: View, BottomContent: View>: View {
    private let topContent: TopContent
    private let bottomContent: BottomContent

    @Environment(\.colorScheme) private var colorScheme

    public init(
        @ViewBuilder top: () -> TopContent,
        @ViewBuilder bottom: () -> BottomContent
    ) {
        self.topContent = top()
        self.bottomContent = bottom()
    }

    public var body: some View {
        VStack(spacing: 0) {
            topContent
                .padding(.top, 22)
                .padding(.horizontal, 24)
                .padding(.bottom, 26)

            perforationDivider

            bottomContent
                .padding(.top, 16)
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
        }
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(ThresholdTheme.bgCard)
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(ThresholdTheme.borderHairline, lineWidth: 1)
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(
            color: .black.opacity(colorScheme == .dark ? 0.48 : 0.10),
            radius: colorScheme == .dark ? 27 : 18,
            x: 0,
            y: colorScheme == .dark ? 20 : 10
        )
    }

    private var perforationDivider: some View {
        ZStack {
            PerforationLine()
                .stroke(
                    ThresholdTheme.borderPerforation,
                    style: StrokeStyle(lineWidth: 1, dash: [4, 4])
                )
                .frame(height: 1)
                .padding(.horizontal, 18)

            HStack {
                ticketNotch
                    .offset(x: -11)
                Spacer()
                ticketNotch
                    .offset(x: 11)
            }
        }
        .frame(height: 20)
    }

    private var ticketNotch: some View {
        Circle()
            .fill(ThresholdTheme.bgCanvas)
            .frame(width: 20, height: 20)
            .overlay(
                Circle()
                    .stroke(ThresholdTheme.borderHairline, lineWidth: 1)
            )
    }
}

private struct PerforationLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}
