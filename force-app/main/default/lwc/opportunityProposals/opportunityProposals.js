import { LightningElement, track, wire, api } from 'lwc';
import getProposals from '@salesforce/apex/ProposalController.getProposals';
import getCategories from '@salesforce/apex/ProposalController.getCategories';
import saveProposal from '@salesforce/apex/ProposalController.saveProposal';
import searchProducts from '@salesforce/apex/ProposalController.searchProducts';
import sendProposal from '@salesforce/apex/ProposalController.sendProposal';
import deleteProposal from '@salesforce/apex/ProposalController.deleteProposal';
import { refreshApex } from '@salesforce/apex';
import { ShowToastEvent } from "lightning/platformShowToastEvent";

/**
 * OpportunityProposals LWC
 * Manages product search and selection for creating opportunity proposals.
 * Users can search for products by category and name, select multiple products,
 * and add them to a proposal that gets saved with the opportunity record.
 */
export default class OpportunityProposals extends LightningElement {

    // ============== LIFECYCLE & WIRE SERVICES ==============
    
    // Opportunity record ID passed from parent component
    @api recordId;

    // Draft values for the editable datatable (used for quantity updates)
    draftValues = [];
    
    // Wired query to fetch existing proposals for this opportunity
    @wire(getProposals, { opportunityId: '$recordId' })
    wiredProposals(result) {
        this.wiredProposalsResult = result;
        const { error, data } = result;
        
        if (data) {
            this.proposals = data.map(p => ({
                Id: p.Id,
                Name: p.Name,
                Status__c: p.Status__c,
                Total_Price__c: p.Total_Price__c,
                Total_Discount__c: p.Total_Discount__c,
                // Map each proposal to include an URL
                proposalUrl: `/${p.Id}`,
            }));
        } else if (error) {
            console.error('Error fetching proposals:', error);
        }
    };
    
    // Fetches all available product categories from Salesforce
    @wire(getCategories)
    wiredCategories({ error, data }) {
        if (data) {
            this.categories = data.map(item => ({
                label: item.Name,
                value: item.Id,
                description: item.Description__c
            }));
            this.categories.unshift({
                label: 'All Categories',
                value: null,
                description: 'Search across all categories'
            });
        } else if (error) {
            console.error('Error fetching categories:', error);
        }
    }

    // ============== STATE & CONFIGURATION ==============
    
    // Proposals fetched from Apex (populated from wiredProposals)
    @track proposals = [];
    // Category list for combobox (populated from wiredCategories)
    @track categories = [];

    @track selectedProposalIds = [];
    
    // Search filter: product name input value
    @track productName = '';
    // Search filter: selected category
    @track selectedCategory = null;
    // Search results from Apex searchProducts call
    @track searchResults = [];
    // IDs of products selected via checkboxes in search results table
    @track selectedSearchResultIds = [];
    // Products added to the proposal (pending save)
    @track proposalProducts = [];
    
    // Modal visibility state
    @track showModal = false;
    // Save button disabled when proposalProducts is empty
    @track disableSave = true;

    // Spinner visibility state
    @track showProposalListSpinner = false;
    @track showProductsListSpinner = false;
    
    // Column config for main Proposals List datatable
    columns = [
        { label: 'Name', fieldName: 'proposalUrl', type: 'url', typeAttributes: { label: { fieldName: 'Name' } } },
        { label: 'Status', fieldName: 'Status__c' },
        { label: 'Total Price', fieldName: 'Total_Price__c' },
        { label: 'Total Discount', fieldName: 'Total_Discount__c' },
        { type: 'action', typeAttributes: { rowActions: this.getRowActions } }
    ];
    // Row actions remain visible for all proposals, but only drafts are actionable.
    getRowActions(row, doneCallback) {
        const disabled = row.Status__c !== 'Draft';
        doneCallback([
            { label: 'Send', name: 'send', disabled },
            { label: 'Delete', name: 'delete', disabled }
        ]);
    }

    // ============== COMPUTED PROPERTIES ==============

    // Column config for search results table: Name (with green styling for added items) and row actions
    get searchColumns() {
        return [
            {
                label: 'Category',
                fieldName: 'Category'
            },
            {
                label: 'Product Name',
                fieldName: 'displayName', 
                cellAttributes: { class: { fieldName: 'addedClass' } }
            },
            {
                label: 'Amount',
                fieldName: 'Price_after_discount__c'
            },
            {
                type: 'action',
                typeAttributes: {
                    rowActions: this.getSearchRowActions
                }
            }
        ];
    }

    // Column config for added products table: Name and remove action
    get proposalColumns() {
        return [
            { label: 'Name', fieldName: 'Name' },
            { label: 'Quantity', fieldName: 'Quantity__c' , editable: true},
            {
                type: 'action',
                typeAttributes: {
                    rowActions: this.getProposalRowActions
                }
            }
        ];
    }
    // Returns row actions for added products: 'Remove'
    getProposalRowActions = (row, doneCallback) => {
        doneCallback([
            {
                label: 'Remove',
                name: 'remove'
            }
        ]);
    }

    get hasSearchResults() {
        return this.searchResults && this.searchResults.length > 0;
    }

    get hasProposalProducts() {
        return this.proposalProducts && this.proposalProducts.length > 0;
    }

    // Getter: determines if the "Add Selected" button should be shown
    // Returns true if any checked rows are not already in proposalProducts
    get hasSelectedSearchResults() {
        return this.selectedSearchResultIds && this.selectedSearchResultIds.some(id => !this.proposalProducts.some(p => p.Id === id));
    }

    get hasSelectedProposals() {
        return this.selectedProposalIds && this.selectedProposalIds.length > 0;
    }


    // ============== MAIN PROPOSALS HANDLERS ==============
    
    // Opens the new proposal modal when the "New" button is clicked
    handleAddNewProposal() {
        this.showModal = true;
    }

    // Handles the refresh button click: refreshes the proposals list and shows a toast on failure
    async handleProposalsListRefresh() {
        this.showProposalListSpinner = true;
        
        try {
            const refreshed = await this.refreshProposalList();
            if (!refreshed) {
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Refresh failed',
                    message: 'The proposal list could not be refreshed. See the browser console for details.',
                    variant: 'error'
                }));
            }
        } catch (error) {
            console.error('Unexpected error while refreshing proposals:', error);
            this.dispatchEvent(new ShowToastEvent({
                title: 'Refresh failed',
                message: error.body?.message || error.message || 'An unexpected error occurred.',
                variant: 'error'
            }));
        } finally {
            this.showProposalListSpinner = false;
        }
    }

    handleProposalRowSelection(event) {
        const selectedRows = event.detail.selectedRows || [];
        this.selectedProposalIds = selectedRows.map(row => row.Id);
    }

    async handleSelectedProposalAction(action, actionVerb, completedWord) {
        if (!this.hasSelectedProposals) {
            return;
        }

        const drafts = this.getSelectedDraftProposals();
        if (drafts.length === 0) {
            return;
        }

        const skippedCount = this.selectedProposalIds.length - drafts.length;
        this.showProposalListSpinner = true;

        try {
            const results = await Promise.allSettled(
                drafts.map(({ Id }) => action({ proposalId: Id }))
            );

            results.forEach((result, index) => {
                if (result.status === 'rejected') {
                    console.error(
                        `Error ${actionVerb.toLowerCase()} proposal ${drafts[index].Id}:`,
                        result.reason
                    );
                }
            });

            const completedCount = results.filter(
                result => result.status === 'fulfilled'
            ).length;
            const failedCount = results.length - completedCount;
            const refreshed = await this.refreshProposalList();

            const details = [`${completedCount} ${completedWord}`];
            if (failedCount) {
                details.push(`${failedCount} failed`);
            }
            if (skippedCount) {
                details.push(`${skippedCount} non-draft proposal(s) skipped`);
            }
            if (!refreshed) {
                details.push('The proposal list could not be refreshed.');
            }

            const hasErrors = failedCount > 0 || !refreshed;
            const hasSkipped = skippedCount > 0;
            this.dispatchEvent(new ShowToastEvent({
                title: hasErrors
                    ? `${actionVerb} incomplete`
                    : hasSkipped
                        ? `${actionVerb} completed with skipped proposals`
                        : `${actionVerb} complete`,
                message: details.join('; '),
                variant: hasErrors ? 'error' : hasSkipped ? 'warning' : 'success'
            }));
        } catch (error) {
            this.dispatchEvent(new ShowToastEvent({
                title: `Error ${actionVerb.toLowerCase()} proposals`,
                message: error.body?.message || error.message || 'An unexpected error occurred.',
                variant: 'error'
            }));
            console.error(`Error ${actionVerb.toLowerCase()} selected proposals:`, error);
        } finally {
            this.showProposalListSpinner = false;
            this.selectedProposalIds = [];
        }
    }

    getSelectedDraftProposals() {
        const selectedIds = new Set(this.selectedProposalIds);
        const drafts = this.proposals.filter(
            proposal => selectedIds.has(proposal.Id) && proposal.Status__c === 'Draft'
        );

        if (drafts.length === 0) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'No draft proposals selected',
                message: 'Only Proposals in status \'Draft\' can be processed.',
                variant: 'warning'
            }));
        }

        return drafts;
    }

    async refreshProposalList() {
        try {
            await refreshApex(this.wiredProposalsResult);
            return true;
        } catch (error) {
            console.error('Error refreshing proposals:', error);
            return false;
        }
    }

    async handleDeleteSelectedProposals() {
        await this.handleSelectedProposalAction(deleteProposal, 'Deleting', 'deleted');
    }

    async handleSendSelectedProposals() {
        await this.handleSelectedProposalAction(sendProposal, 'Sending', 'sent');
    }

    // Handles row actions for the main proposals datatable: send or delete a proposal
    async handleProposalRowAction(event) {
        const { action, row } = event.detail;
        if (row.Status__c !== 'Draft') {
            return;
        }

        try {
            if (action.name === 'send') {
                this.showProposalListSpinner = true;
                await sendProposal({ proposalId: row.Id });
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Success',
                    message: 'Proposal sent successfully.',
                    variant: 'success'
                }));
            } else if (action.name === 'delete') {
                this.showProposalListSpinner = true;
                await deleteProposal({ proposalId: row.Id });
                this.dispatchEvent(new ShowToastEvent({
                    title: 'Success',
                    message: 'Proposal deleted successfully.',
                    variant: 'success'
                }));
            } else {
                return;
            }

            await refreshApex(this.wiredProposalsResult);
            this.showProposalListSpinner = false;
        } catch (error) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Proposal action failed',
                message: error.body?.message || error.message || 'An unexpected error occurred.',
                variant: 'error'
            }));
            console.error('Error performing proposal row action:', error);
        }
    }

    // ============== SEARCH MODAL UI ==============
    
    // Updates selectedCategory from combobox change
    handleCategoryChange(event) {
        this.selectedCategory = event.detail.value;
    }

    // Updates productName from search input
    handleProductSearch(event) {
        this.productName = event.target.value;
    }

    // Searches for products by category and name, updates searchResults and refreshes display
    async handleSearch() {
        try {
            this.showProductsListSpinner = true;
            
            const foundProducts = await searchProducts({
                categoryId: this.selectedCategory,
                name: this.productName
            });
            
            this.searchResults = foundProducts.map(p => ({ 
                Id: p.Id,
                Name: p.Name,
                Category: p.Category__r.Name,
                Price_after_discount__c: p.Price_after_discount__c
            }));
            this.refreshSearchResultsDisplay();
        } catch (error) {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Product search failed',
                message: error.body?.message || error.message || 'An unexpected error occurred.',
                variant: 'error'
            }));
            console.error('Error searching products:', error);
        } finally {
            this.showProductsListSpinner = false;
        }


    }

    // Closes the modal without saving
    handleCancel() {
        this.showModal = false;
    }

    // Saves the proposal with selected products and quantities, then refreshes the proposals list
    async handleSave() {
        try {
            this.showProposalListSpinner = true;
            this.showProductsListSpinner = true;
            
            await saveProposal({
                opportunityId: this.recordId,
                proposalProducts: this.proposalProducts.map(product => ({
                    Product__c: product.Id,
                    Quantity__c: product.Quantity__c
                }))
            });

            this.showModal = false;
            this.proposalProducts = [];
            this.searchResults = [];
            this.disableSave = true;

            // Show success toast
            this.dispatchEvent(new ShowToastEvent({
                title: 'Success',
                message: 'Proposal saved successfully',
                variant: 'success'
            }));

            // Refresh the proposals list after saving
            await refreshApex(this.wiredProposalsResult);

        } catch (error) {
            // Show error toast
            this.dispatchEvent(new ShowToastEvent({
                title: 'Error saving proposal',
                message: error.body ? error.body.message : 'Unknown error',
                variant: 'error'
            }));
            console.error(error);
        } finally {
            this.showProposalListSpinner = false;
            this.showProductsListSpinner = false;
            this.draftValues = [];
        }
    }   

    // ============== ROW ACTIONS & SELECTION ==============
    
    // Routes row action from search results table (add single product)
    handleSearchResultRowAction(event) {
        const actionName = event.detail.action.name;
        const row = event.detail.row;
        if (actionName === 'add') {
            this.addProductToProposal(row);
        }
    }

    // Updates selectedSearchResultIds when user checks/unchecks rows
    // Filters out products already in proposalProducts to prevent duplicate selection
    handleSearchResultSelection(event) {
        const selectedRows = event.detail.selectedRows || [];
        // filter out rows that are already in proposalProducts
        this.selectedSearchResultIds = selectedRows
            .filter(r => !this.proposalProducts.some(p => p.Id === r.Id))
            .map(r => r.Id);
    }

    // Routes row action from added products table (remove product)
    handleAddedProductRowAction(event) {
        const actionName = event.detail.action.name;
        const row = event.detail.row;
        if (actionName === 'remove') {
            this.removeProductFromProposal(row.Id);
        }
    }

    // Returns row actions for search results: 'Add' (or 'Added' disabled if already in proposal)
    getSearchRowActions = (row, doneCallback) => {
        const disabled = this.proposalProducts.some(p => p.Id === row.Id);
        doneCallback([
            {
                label: disabled ? 'Added' : 'Add',
                name: 'add',
                disabled
            }
        ]);
    }


    // ============== PRODUCT MANAGEMENT ==============
    
    // Adds a product to proposalProducts if not already present
    // Updates display and enables Save button
    addProductToProposal(product) {
        if (!this.proposalProducts.some(p => p.Id === product.Id)) {
            this.proposalProducts = [...this.proposalProducts, { ...product, Quantity__c: 1 }]; // Default quantity to 1
        }
        this.disableSave = (this.proposalProducts.length === 0);
        this.refreshSearchResultsDisplay();
    }

    // Removes a product from proposalProducts by ID
    // Updates display and button state
    removeProductFromProposal(productId) {
        this.proposalProducts = this.proposalProducts.filter(p => p.Id !== productId);
        this.disableSave = this.proposalProducts.length === 0;
        this.refreshSearchResultsDisplay();
    }

    // Adds all selected products (via checkboxes) to proposalProducts and clears selection
    addSelectedProductsToProposal() {
        this.selectedSearchResultIds.forEach(id => {
            const product = this.searchResults.find(p => p.Id === id);
            if (product) {
                this.addProductToProposal(product);
            } 
        });
        this.selectedSearchResultIds = [];
    }

    // Updates searchResults display to show '[Added]' label in green for products already in proposal
    // Called after every search, add, or remove operation
    refreshSearchResultsDisplay() {
        if (!this.searchResults) {
            return;
        } 
        const addedIds = new Set(this.proposalProducts.map(p => p.Id));
        this.searchResults = this.searchResults.map(r => {
            const isAdded = addedIds.has(r.Id);
            return {
                ...r,
                displayName: isAdded 
                    ? `${r.Name} [Added]` 
                    : r.Name,
                addedClass: isAdded 
                    ? 'slds-text-color_success'
                    : ''
            };
        });
    }



    /// ============== CELL CHANGE (QUANTITY) HANDLER FOR EDITABLE DATATABLE ==============

    handleCellChange(event) {
        const { draftValues } = event.detail;
        this.draftValues = draftValues;
        
        // Update the proposalProducts with the draft quantity values
        draftValues.forEach(draft => {
            const index = this.proposalProducts.findIndex(p => p.Id === draft.Id);
            if (index !== -1) {
                this.proposalProducts[index] = { ...this.proposalProducts[index], ...draft };
            }
        });
    }

}