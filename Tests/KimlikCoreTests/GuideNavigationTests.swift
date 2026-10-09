import KimlikCore
import Testing

struct GuideNavigationTests {
    @Test func navigationStaysWithinGuidePages() {
        var navigation = GuideNavigation()
        navigation.back()
        #expect(navigation.page == 0)
        #expect(!navigation.isLastPage)
        for expected in 1..<GuideNavigation.pageCount {
            navigation.next()
            #expect(navigation.page == expected)
        }
        #expect(navigation.isLastPage)
        navigation.next()
        #expect(navigation.page == GuideNavigation.pageCount - 1)
        for expected in (0..<(GuideNavigation.pageCount - 1)).reversed() {
            navigation.back()
            #expect(navigation.page == expected)
        }
        #expect(!navigation.isLastPage)
    }
}
